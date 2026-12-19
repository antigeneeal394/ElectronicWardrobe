import { image } from '@kit.ImageKit';
import { faceDetector, subjectSegmentation } from '@kit.CoreVisionKit';
import { fileIo } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { ImageStorageService } from './ImageStorageService';
import {
  applyHeadAndChinMaskRgba,
  BackgroundRemovalResult,
  computeFaceCropRect,
  computeOpaqueBoundingBox,
  computeTargetDecodeSize,
  PixelRect,
  PixelSize,
  removeSolidBackgroundRgba,
  translateCropRectToSubImage
} from '../engine/CutoutProcessor';

const DOMAIN: number = 0x1007;
const TAG: string = 'CutoutService';

export interface CutoutOutcome {
  success: boolean;
  outputPath: string;
  rawPath: string;
  engine: string;
  faceDetected: boolean;
  message: string;
}

interface SubjectSegResult {
  pixelMap: image.PixelMap;
  subjectRect: PixelRect;
}

/**
 * 端侧全离线智能抠图与人脸抠取服务：
 * - 衣物自动抠图：优先调用 HarmonyOS Core Vision Kit 主体分割（subjectSegmentation），
 *   自动剥离背景并裁去透明白边保存为透明 PNG；当设备/模拟器不支持端侧 AI 分割时自动无缝降级为离线边缘泛洪去背景算法。
 * - 真人头像抠脸：融合 faceDetector 人脸框定位 + subjectSegmentation 人像发丝分割 + 下颌平滑淡出蒙版，
 *   精准抠出她的脸与发型（自动切除原照片衣领/肩膀）并输出透明 PNG，无网即可稳定运行。
 */
export class CutoutService {
  private static instance: CutoutService | null = null;

  static getInstance(): CutoutService {
    if (CutoutService.instance === null) {
      CutoutService.instance = new CutoutService();
    }
    return CutoutService.instance;
  }

  /**
   * 选图并自动抠出衣物透明 PNG 存入离线沙箱
   */
  async pickAndCutoutGarment(tolerance: number = 36): Promise<CutoutOutcome> {
    const rawPath: string = await ImageStorageService.getInstance().pickAndPersistClothingImage();
    if (rawPath.length === 0) {
      return {
        success: false,
        outputPath: '',
        rawPath: '',
        engine: '',
        faceDetected: false,
        message: '已取消选图'
      };
    }
    return this.extractGarmentCutout(rawPath, tolerance, false);
  }

  /**
   * 对已有沙箱衣物原图执行离线自动抠图
   */
  async extractGarmentCutout(
    rawRelativePath: string,
    tolerance: number = 36,
    forceLocalFallback: boolean = false
  ): Promise<CutoutOutcome> {
    const storage: ImageStorageService = ImageStorageService.getInstance();
    const absPath: string = storage.getAbsolutePath(rawRelativePath);
    if (absPath.length === 0) {
      return {
        success: false,
        outputPath: rawRelativePath,
        rawPath: rawRelativePath,
        engine: '',
        faceDetected: false,
        message: '沙箱路径不可用，保留原图'
      };
    }

    let basePixelMap: image.PixelMap | null = null;
    let workingPixelMap: image.PixelMap | null = null;
    try {
      basePixelMap = await this.decodeEditableRgbaPixelMap(absPath, 768);
      if (basePixelMap === null) {
        return {
          success: false,
          outputPath: rawRelativePath,
          rawPath: rawRelativePath,
          engine: '',
          faceDetected: false,
          message: '图片解码失败，保留原图'
        };
      }

      let engineUsed: string = '';
      if (!forceLocalFallback) {
        const segRes: SubjectSegResult | null = await this.trySubjectSegmentation(basePixelMap);
        if (segRes !== null) {
          workingPixelMap = segRes.pixelMap;
          engineUsed = 'core_vision';
        }
      }

      if (workingPixelMap !== null) {
        // 端侧 AI 主体分割成功：读取像素并自动裁去多余透明边距
        const fgInfo: image.ImageInfo = await workingPixelMap.getImageInfo();
        const editableFg: image.PixelMap = await this.ensureEditableClone(workingPixelMap, fgInfo);
        await this.safeReleasePixelMap(workingPixelMap);
        workingPixelMap = editableFg;

        const trimmedBounds: PixelRect = await this.findOpaqueBoundsOfPixelMap(workingPixelMap, 0.04);
        await this.safeCropPixelMap(workingPixelMap, trimmedBounds);
      } else {
        // 端侧 AI 不可用（或用户手动选择本地去纯色背景）：离线边缘泛洪去背景 + 羽化 + 自动裁边
        const info: image.ImageInfo = await basePixelMap.getImageInfo();
        const byteCount: number = basePixelMap.getPixelBytesNumber();
        const buf = new ArrayBuffer(byteCount);
        await basePixelMap.readPixelsToBuffer(buf);
        const rgba = new Uint8Array(buf);
        const bgRes: BackgroundRemovalResult = removeSolidBackgroundRgba(
          rgba,
          info.size.width,
          info.size.height,
          tolerance
        );
        if (!bgRes.applied) {
          return {
            success: false,
            outputPath: rawRelativePath,
            rawPath: rawRelativePath,
            engine: '',
            faceDetected: false,
            message: '背景较复杂，已先保存原图（可调大容差后点击重新抠图）'
          };
        }
        await basePixelMap.writeBufferToPixels(buf);
        await this.safeCropPixelMap(basePixelMap, bgRes.bounds);
        workingPixelMap = basePixelMap;
        basePixelMap = null;
        engineUsed = 'smart_local';
      }

      const outRelPath: string = storage.buildCutoutOutputRelativePath(false);
      const outAbsPath: string = storage.getAbsolutePath(outRelPath);
      const packed: boolean = await this.packPixelMapToPng(workingPixelMap, outAbsPath);
      if (!packed) {
        return {
          success: false,
          outputPath: rawRelativePath,
          rawPath: rawRelativePath,
          engine: '',
          faceDetected: false,
          message: '透明 PNG 写入失败，已保留原图'
        };
      }

      return {
        success: true,
        outputPath: outRelPath,
        rawPath: rawRelativePath,
        engine: engineUsed,
        faceDetected: false,
        message: engineUsed === 'core_vision' ? '已用端侧 AI 自动抠出衣物存入衣柜' : '已用本地算法自动抠出衣物存入衣柜'
      };
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'extractGarmentCutout error: %{public}s', error.message);
      return {
        success: false,
        outputPath: rawRelativePath,
        rawPath: rawRelativePath,
        engine: '',
        faceDetected: false,
        message: '自动抠图异常，已自动保留原图'
      };
    } finally {
      await this.safeReleasePixelMap(workingPixelMap);
      await this.safeReleasePixelMap(basePixelMap);
    }
  }

  /**
   * 选图并自动检测人脸、抠出真人头像（保留发丝与脸庞，切除原照片背景与衣领）
   */
  async pickAndCutoutFace(tolerance: number = 36): Promise<CutoutOutcome> {
    const rawPath: string = await ImageStorageService.getInstance().pickAndPersistPortraitImage();
    if (rawPath.length === 0) {
      return {
        success: false,
        outputPath: '',
        rawPath: '',
        engine: '',
        faceDetected: false,
        message: '已取消选择头像'
      };
    }
    return this.extractFaceCutout(rawPath, tolerance);
  }

  /**
   * 对已上传人像原图执行离线抠脸
   */
  async extractFaceCutout(rawRelativePath: string, tolerance: number = 36): Promise<CutoutOutcome> {
    const storage: ImageStorageService = ImageStorageService.getInstance();
    const absPath: string = storage.getAbsolutePath(rawRelativePath);
    if (absPath.length === 0) {
      return {
        success: false,
        outputPath: '',
        rawPath: rawRelativePath,
        engine: '',
        faceDetected: false,
        message: '当前预览环境无法访问本地沙箱，请在真机/模拟器体验抠脸'
      };
    }

    let srcPixelMap: image.PixelMap | null = null;
    let segPixelMap: image.PixelMap | null = null;
    let targetPixelMap: image.PixelMap | null = null;
    try {
      srcPixelMap = await this.decodeEditableRgbaPixelMap(absPath, 720);
      if (srcPixelMap === null) {
        return {
          success: false,
          outputPath: '',
          rawPath: rawRelativePath,
          engine: '',
          faceDetected: false,
          message: '人像解码失败，请换一张清晰正面照重试'
        };
      }

      const srcInfo: image.ImageInfo = await srcPixelMap.getImageInfo();
      const imgW: number = srcInfo.size.width;
      const imgH: number = srcInfo.size.height;

      // 第 1 步：端侧离线人脸检测，精确定位人脸矩形框
      const detectedRect: PixelRect | null = await this.tryDetectPrimaryFace(srcPixelMap);
      const faceDetected: boolean = detectedRect !== null;
      const cropRect: PixelRect = computeFaceCropRect(
        imgW,
        imgH,
        detectedRect !== null ? detectedRect.x : 0,
        detectedRect !== null ? detectedRect.y : 0,
        detectedRect !== null ? detectedRect.width : 0,
        detectedRect !== null ? detectedRect.height : 0,
        faceDetected
      );

      // 第 2 步：尝试端侧 AI 主体分割（去除人物背景、完整保留发丝与耳朵轮廓）
      const segRes: SubjectSegResult | null = await this.trySubjectSegmentation(srcPixelMap);
      const hasAiAlpha: boolean = segRes !== null;
      let engineUsed: string = hasAiAlpha ? 'core_vision' : 'smart_local';
      let effectiveCropRect: PixelRect = cropRect;

      if (segRes !== null) {
        segPixelMap = segRes.pixelMap;
        const segInfo: image.ImageInfo = await segPixelMap.getImageInfo();
        effectiveCropRect = translateCropRectToSubImage(
          cropRect,
          imgW,
          imgH,
          segInfo.size.width,
          segInfo.size.height,
          segRes.subjectRect.x,
          segRes.subjectRect.y
        );
        targetPixelMap = await this.ensureEditableClone(segPixelMap, segInfo);
        await this.safeReleasePixelMap(segPixelMap);
        segPixelMap = null;
      } else {
        targetPixelMap = srcPixelMap;
        srcPixelMap = null;
      }

      // 第 3 步：裁剪到含发型与下颌的人头区域，再施加下颌/头像羽化蒙版切除原照片肩膀衣领
      await this.safeCropPixelMap(targetPixelMap, effectiveCropRect);
      const croppedInfo: image.ImageInfo = await targetPixelMap.getImageInfo();
      const byteLen: number = targetPixelMap.getPixelBytesNumber();
      const buf = new ArrayBuffer(byteLen);
      await targetPixelMap.readPixelsToBuffer(buf);
      const rgba = new Uint8Array(buf);
      const tightBounds: PixelRect = applyHeadAndChinMaskRgba(
        rgba,
        croppedInfo.size.width,
        croppedInfo.size.height,
        hasAiAlpha,
        tolerance
      );
      await targetPixelMap.writeBufferToPixels(buf);
      await this.safeCropPixelMap(targetPixelMap, tightBounds);

      // 第 4 步：输出带完整透明通道的 PNG 至沙箱 avatar 目录
      const outRelPath: string = storage.buildCutoutOutputRelativePath(true);
      const outAbsPath: string = storage.getAbsolutePath(outRelPath);
      const packed: boolean = await this.packPixelMapToPng(targetPixelMap, outAbsPath);
      if (!packed) {
        return {
          success: false,
          outputPath: '',
          rawPath: rawRelativePath,
          engine: '',
          faceDetected: faceDetected,
          message: '抠脸结果保存失败，请重试'
        };
      }

      const tipText: string = hasAiAlpha
        ? (faceDetected ? '✨ 已识别人脸并精准抠出真人头像' : '✨ 已抠出人像头部，可微调大小与位置')
        : (faceDetected ? '✨ 已定位人脸并生成离线抠脸头像' : '✨ 已生成离线头像抠图，可微调大小与位置');

      return {
        success: true,
        outputPath: outRelPath,
        rawPath: rawRelativePath,
        engine: engineUsed,
        faceDetected: faceDetected,
        message: tipText
      };
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'extractFaceCutout error: %{public}s', error.message);
      return {
        success: false,
        outputPath: '',
        rawPath: rawRelativePath,
        engine: '',
        faceDetected: false,
        message: '抠脸处理失败，请换一张正面照片重试'
      };
    } finally {
      await this.safeReleasePixelMap(targetPixelMap);
      await this.safeReleasePixelMap(segPixelMap);
      await this.safeReleasePixelMap(srcPixelMap);
    }
  }

  private async decodeEditableRgbaPixelMap(absPath: string, maxSide: number): Promise<image.PixelMap | null> {
    let file: fileIo.File | null = null;
    let imgSource: image.ImageSource | null = null;
    try {
      file = fileIo.openSync(absPath, fileIo.OpenMode.READ_ONLY);
      imgSource = image.createImageSource(file.fd);
      const info: image.ImageInfo = await imgSource.getImageInfo();
      const targetSize: PixelSize = computeTargetDecodeSize(info.size.width, info.size.height, maxSide);
      const decodeOpts: image.DecodingOptions = {
        editable: true,
        desiredPixelFormat: image.PixelMapFormat.RGBA_8888,
        desiredSize: {
          width: targetSize.width,
          height: targetSize.height
        }
      };
      return await imgSource.createPixelMap(decodeOpts);
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'decodeEditableRgbaPixelMap failed: %{public}s', error.message);
      return null;
    } finally {
      if (imgSource !== null) {
        try {
          await imgSource.release();
        } catch (_err) {
          // ignore
        }
      }
      if (file !== null) {
        try {
          fileIo.closeSync(file);
        } catch (_err) {
          // ignore
        }
      }
    }
  }

  private async trySubjectSegmentation(pixelMap: image.PixelMap): Promise<SubjectSegResult | null> {
    let initialized: boolean = false;
    try {
      initialized = await subjectSegmentation.init();
      if (!initialized) {
        return null;
      }
      const visionInfo: subjectSegmentation.VisionInfo = {
        pixelMap: pixelMap
      };
      const config: subjectSegmentation.SegmentationConfig = {
        maxCount: 1,
        enableSubjectDetails: false,
        enableSubjectForegroundImage: true
      };
      const result: subjectSegmentation.SegmentationResult = await subjectSegmentation.doSegmentation(
        visionInfo,
        config
      );
      if (result.subjectCount > 0 && result.fullSubject !== undefined && result.fullSubject.foregroundImage !== undefined) {
        const sr: subjectSegmentation.Rectangle = result.fullSubject.subjectRectangle;
        const rect: PixelRect = {
          x: sr !== undefined ? Math.round(sr.left) : 0,
          y: sr !== undefined ? Math.round(sr.top) : 0,
          width: sr !== undefined ? Math.round(sr.width) : 0,
          height: sr !== undefined ? Math.round(sr.height) : 0
        };
        return {
          pixelMap: result.fullSubject.foregroundImage,
          subjectRect: rect
        };
      }
      return null;
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'CoreVision subjectSegmentation unavailable, fallback to local: %{public}s', error.message);
      return null;
    } finally {
      if (initialized) {
        try {
          await subjectSegmentation.release();
        } catch (_err) {
          // ignore
        }
      }
    }
  }

  private async tryDetectPrimaryFace(pixelMap: image.PixelMap): Promise<PixelRect | null> {
    let initialized: boolean = false;
    try {
      initialized = await faceDetector.init();
      if (!initialized) {
        return null;
      }
      const visionInfo: faceDetector.VisionInfo = {
        pixelMap: pixelMap
      };
      const faces: faceDetector.Face[] = await faceDetector.detect(visionInfo);
      if (faces.length === 0) {
        return null;
      }
      // 选取面积最大的主体人脸框
      let primary: faceDetector.Face = faces[0];
      let maxArea: number = primary.rect.width * primary.rect.height;
      for (let i = 1; i < faces.length; i++) {
        const area: number = faces[i].rect.width * faces[i].rect.height;
        if (area > maxArea) {
          maxArea = area;
          primary = faces[i];
        }
      }
      return {
        x: Math.round(primary.rect.left),
        y: Math.round(primary.rect.top),
        width: Math.round(primary.rect.width),
        height: Math.round(primary.rect.height)
      };
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'CoreVision faceDetector unavailable, fallback to portrait center: %{public}s', error.message);
      return null;
    } finally {
      if (initialized) {
        try {
          await faceDetector.release();
        } catch (_err) {
          // ignore
        }
      }
    }
  }

  private async ensureEditableClone(src: image.PixelMap, info: image.ImageInfo): Promise<image.PixelMap> {
    const byteLen: number = src.getPixelBytesNumber();
    const buf = new ArrayBuffer(byteLen);
    await src.readPixelsToBuffer(buf);
    const opts: image.InitializationOptions = {
      editable: true,
      pixelFormat: info.pixelFormat,
      srcPixelFormat: info.pixelFormat,
      size: {
        width: info.size.width,
        height: info.size.height
      }
    };
    return await image.createPixelMap(buf, opts);
  }

  private async findOpaqueBoundsOfPixelMap(pixelMap: image.PixelMap, padRatio: number): Promise<PixelRect> {
    const info: image.ImageInfo = await pixelMap.getImageInfo();
    const byteLen: number = pixelMap.getPixelBytesNumber();
    const buf = new ArrayBuffer(byteLen);
    await pixelMap.readPixelsToBuffer(buf);
    const rgba = new Uint8Array(buf);
    return computeOpaqueBoundingBox(rgba, info.size.width, info.size.height, 18, padRatio);
  }

  private async safeCropPixelMap(pixelMap: image.PixelMap, rect: PixelRect): Promise<void> {
    const info: image.ImageInfo = await pixelMap.getImageInfo();
    if (rect.width <= 0 || rect.height <= 0 || info.size.width <= 0 || info.size.height <= 0) {
      return;
    }
    const clampedX: number = Math.max(0, Math.min(info.size.width - 1, Math.round(rect.x)));
    const clampedY: number = Math.max(0, Math.min(info.size.height - 1, Math.round(rect.y)));
    const clampedW: number = Math.max(1, Math.min(Math.round(rect.width), info.size.width - clampedX));
    const clampedH: number = Math.max(1, Math.min(Math.round(rect.height), info.size.height - clampedY));
    if (clampedX === 0 && clampedY === 0 && clampedW >= info.size.width && clampedH >= info.size.height) {
      return;
    }
    const region: image.Region = {
      x: clampedX,
      y: clampedY,
      size: {
        width: clampedW,
        height: clampedH
      }
    };
    await pixelMap.crop(region);
  }

  private async packPixelMapToPng(pixelMap: image.PixelMap, outAbsPath: string): Promise<boolean> {
    let outFile: fileIo.File | null = null;
    let packer: image.ImagePacker | null = null;
    try {
      outFile = fileIo.openSync(
        outAbsPath,
        fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC
      );
      packer = image.createImagePacker();
      const packOpts: image.PackingOption = {
        format: 'image/png',
        quality: 100
      };
      await packer.packToFile(pixelMap, outFile.fd, packOpts);
      return true;
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'packPixelMapToPng failed: %{public}s', error.message);
      return false;
    } finally {
      if (packer !== null) {
        try {
          await packer.release();
        } catch (_err) {
          // ignore
        }
      }
      if (outFile !== null) {
        try {
          fileIo.closeSync(outFile);
        } catch (_err) {
          // ignore
        }
      }
    }
  }

  private async safeReleasePixelMap(pixelMap: image.PixelMap | null): Promise<void> {
    if (pixelMap === null) {
      return;
    }
    try {
      await pixelMap.release();
    } catch (_err) {
      // ignore release errors
    }
  }
}
