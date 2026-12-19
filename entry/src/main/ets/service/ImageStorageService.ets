import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { fileIo, fileUri, picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  EmbeddedMediaAsset,
  isSafeMediaRelativePath,
  normalizeSandboxRelativePath
} from '../data/BackupMigrationHelper';

const DOMAIN: number = 0x1004;
const TAG: string = 'ImageStorageService';
const IMAGE_SUBDIR: string = 'clothing_images';
const AVATAR_SUBDIR: string = 'avatar';
const BACKUP_SUBDIR: string = 'backups';
const MAX_SINGLE_EMBED_BYTES: number = 2 * 1024 * 1024;
const MAX_TOTAL_EMBED_BYTES: number = 20 * 1024 * 1024;
const MAX_IMPORT_FILE_BYTES: number = 36 * 1024 * 1024;

export interface ExternalFileSaveResult {
  status: string;
  uri: string;
  message: string;
}

export interface ExternalFileReadResult {
  status: string;
  content: string;
  message: string;
}

/**
 * 本地离线图片与备份文件管理服务：
 * - 通过系统安全 PhotoViewPicker 选图/拍照（无需申请敏感存储权限）
 * - 通过系统安全 DocumentViewPicker 导出/导入外部完整离线备份包（含 Base64 内嵌抠图与头像）
 * - 自动复制到应用私有沙箱 filesDir（clothing_images / avatar / backups），确保断网与删除相册原图后仍可展示
 */
export class ImageStorageService {
  private static instance: ImageStorageService | null = null;
  private filesDir: string = '';

  static getInstance(): ImageStorageService {
    if (ImageStorageService.instance === null) {
      ImageStorageService.instance = new ImageStorageService();
    }
    return ImageStorageService.instance;
  }

  init(context: common.Context): void {
    this.filesDir = context.filesDir;
    this.ensureDirExists(`${this.filesDir}/${IMAGE_SUBDIR}`);
    this.ensureDirExists(`${this.filesDir}/${AVATAR_SUBDIR}`);
    this.ensureDirExists(`${this.filesDir}/${BACKUP_SUBDIR}`);
  }

  isReady(): boolean {
    return this.filesDir.length > 0;
  }

  private ensureDirExists(dirPath: string): void {
    try {
      if (!fileIo.accessSync(dirPath)) {
        fileIo.mkdirSync(dirPath);
      }
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'ensureDirExists failed: %{public}s', error.message);
    }
  }

  /**
   * 调起系统相册/相机选择器选择单张衣物原图并持久化到离线沙箱
   */
  async pickAndPersistClothingImage(): Promise<string> {
    return this.pickAndPersistImage(IMAGE_SUBDIR, 'raw');
  }

  /**
   * 调起系统相册/相机选择器选择真人头像原图并持久化到离线沙箱
   */
  async pickAndPersistPortraitImage(): Promise<string> {
    return this.pickAndPersistImage(AVATAR_SUBDIR, 'portrait');
  }

  private async pickAndPersistImage(subDir: string, prefix: string): Promise<string> {
    try {
      const options: photoAccessHelper.PhotoSelectOptions = new photoAccessHelper.PhotoSelectOptions();
      options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      options.maxSelectNumber = 1;
      options.isPhotoTakingSupported = true;

      const photoPicker: photoAccessHelper.PhotoViewPicker = new photoAccessHelper.PhotoViewPicker();
      const selectResult: photoAccessHelper.PhotoSelectResult = await photoPicker.select(options);
      if (selectResult.photoUris.length === 0) {
        return '';
      }
      const sourceUri: string = selectResult.photoUris[0];
      return this.copyUriToSandbox(sourceUri, subDir, prefix);
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'pickAndPersistImage failed: %{public}s', error.message);
      return '';
    }
  }

  private copyUriToSandbox(sourceUri: string, subDir: string, prefix: string): string {
    if (this.filesDir.length === 0) {
      return '';
    }
    const targetDir: string = `${this.filesDir}/${subDir}`;
    this.ensureDirExists(targetDir);
    const randNum: number = Math.floor(Math.random() * 100000);
    const relativePath: string = `${subDir}/${prefix}_${Date.now()}_${randNum}.jpg`;
    const destPath: string = `${this.filesDir}/${relativePath}`;

    let srcFile: fileIo.File | null = null;
    try {
      srcFile = fileIo.openSync(sourceUri, fileIo.OpenMode.READ_ONLY);
      fileIo.copyFileSync(srcFile.fd, destPath);
      return relativePath;
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'copyUriToSandbox failed: %{public}s', error.message);
      return '';
    } finally {
      if (srcFile !== null) {
        try {
          fileIo.closeSync(srcFile);
        } catch (_err) {
          // ignore close error
        }
      }
    }
  }

  /**
   * 为自动抠图产物生成沙箱相对路径，并确保目录已创建
   */
  buildCutoutOutputRelativePath(isAvatar: boolean): string {
    const subDir: string = isAvatar ? AVATAR_SUBDIR : IMAGE_SUBDIR;
    const prefix: string = isAvatar ? 'face_cutout' : 'cutout';
    if (this.filesDir.length > 0) {
      this.ensureDirExists(`${this.filesDir}/${subDir}`);
    }
    const randNum: number = Math.floor(Math.random() * 100000);
    return `${subDir}/${prefix}_${Date.now()}_${randNum}.png`;
  }

  /**
   * 获取沙箱相对路径对应的真实文件系统绝对路径
   */
  getAbsolutePath(relativePath: string): string {
    if (relativePath.length === 0 || this.filesDir.length === 0) {
      return '';
    }
    return relativePath.startsWith('/') ? relativePath : `${this.filesDir}/${relativePath}`;
  }

  /**
   * 将沙箱相对路径转为 ArkUI Image 组件可直接加载的本地文件 URI
   */
  resolveDisplayUri(relativePath: string): string {
    if (relativePath.length === 0 || this.filesDir.length === 0) {
      return '';
    }
    if (relativePath.startsWith('file://')) {
      return relativePath;
    }
    const fullPath: string = this.getAbsolutePath(relativePath);
    try {
      if (!fileIo.accessSync(fullPath)) {
        return '';
      }
      return fileUri.getUriFromPath(fullPath);
    } catch (_err) {
      return '';
    }
  }

  /**
   * 删除沙箱中的衣物或头像离线图片
   */
  deleteClothingImage(relativePath: string): void {
    if (relativePath.length === 0 || this.filesDir.length === 0) {
      return;
    }
    const fullPath: string = this.getAbsolutePath(relativePath);
    try {
      if (fileIo.accessSync(fullPath)) {
        fileIo.unlinkSync(fullPath);
      }
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'deleteClothingImage warning: %{public}s', error.message);
    }
  }

  /**
   * 将衣柜离线 JSON 备份写入应用沙箱备份目录
   */
  writeBackupFile(jsonContent: string): string {
    return this.writeNamedBackupFile('wardrobe_backup.json', jsonContent);
  }

  /**
   * 将指定名称的备份或系统快照清单写入应用沙箱 backups 目录
   */
  writeNamedBackupFile(fileName: string, jsonContent: string): string {
    if (this.filesDir.length === 0 || fileName.length === 0 || fileName.includes('..') || fileName.includes('/')) {
      return '';
    }
    const backupDir: string = `${this.filesDir}/${BACKUP_SUBDIR}`;
    this.ensureDirExists(backupDir);
    const fullPath: string = `${backupDir}/${fileName}`;
    let file: fileIo.File | null = null;
    try {
      file = fileIo.openSync(
        fullPath,
        fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC
      );
      fileIo.writeSync(file.fd, jsonContent);
      return fullPath;
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'writeNamedBackupFile failed: %{public}s', error.message);
      return '';
    } finally {
      if (file !== null) {
        try {
          fileIo.closeSync(file);
        } catch (_err) {
          // ignore
        }
      }
    }
  }

  readBackupFile(): string {
    return this.readNamedBackupFile('wardrobe_backup.json');
  }

  readNamedBackupFile(fileName: string): string {
    if (this.filesDir.length === 0 || fileName.length === 0 || fileName.includes('..') || fileName.includes('/')) {
      return '';
    }
    const fullPath: string = `${this.filesDir}/${BACKUP_SUBDIR}/${fileName}`;
    try {
      if (!fileIo.accessSync(fullPath)) {
        return '';
      }
      return fileIo.readTextSync(fullPath);
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'readNamedBackupFile failed: %{public}s', error.message);
      return '';
    }
  }

  /**
   * 检查受控沙箱相对路径文件是否存在
   */
  sandboxFileExists(relativePath: string): boolean {
    if (relativePath.length === 0 || this.filesDir.length === 0) {
      return false;
    }
    const norm: string = normalizeSandboxRelativePath(relativePath);
    if (norm.length === 0) {
      return false;
    }
    try {
      return fileIo.accessSync(`${this.filesDir}/${norm}`);
    } catch (_err) {
      return false;
    }
  }

  /**
   * 按优先级读取沙箱内抠图、原图与真人头像文件并编码为 Base64 内嵌资产（单图 <=2MB，总上限 20MB 防内存溢出）
   */
  exportEmbeddedAssets(relativePaths: string[]): EmbeddedMediaAsset[] {
    const assets: EmbeddedMediaAsset[] = [];
    if (this.filesDir.length === 0) {
      return assets;
    }
    const b64Helper: util.Base64Helper = new util.Base64Helper();
    let accumulatedBytes: number = 0;

    for (let i = 0; i < relativePaths.length; i++) {
      const normPath: string = normalizeSandboxRelativePath(relativePaths[i]);
      if (!isSafeMediaRelativePath(normPath)) {
        continue;
      }
      const fullPath: string = `${this.filesDir}/${normPath}`;
      let file: fileIo.File | null = null;
      try {
        if (!fileIo.accessSync(fullPath)) {
          continue;
        }
        file = fileIo.openSync(fullPath, fileIo.OpenMode.READ_ONLY);
        const stat: fileIo.Stat = fileIo.statSync(file.fd);
        const fileSize: number = stat.size;
        if (fileSize <= 0 || fileSize > MAX_SINGLE_EMBED_BYTES) {
          continue;
        }
        if (accumulatedBytes + fileSize > MAX_TOTAL_EMBED_BYTES) {
          continue;
        }
        const bytes: Uint8Array = this.readFdAllBytes(file.fd, fileSize);
        if (bytes.byteLength === 0) {
          continue;
        }
        const encoded: string = b64Helper.encodeToStringSync(bytes);
        if (encoded.length > 0) {
          assets.push({
            relativePath: normPath,
            base64Data: encoded,
            byteLength: bytes.byteLength
          });
          accumulatedBytes += bytes.byteLength;
        }
      } catch (err) {
        const error: BusinessError = err as BusinessError;
        hilog.warn(DOMAIN, TAG, 'exportEmbeddedAssets skip %{public}s: %{public}s', normPath, error.message);
      } finally {
        if (file !== null) {
          try {
            fileIo.closeSync(file);
          } catch (_err) {
            // ignore close error
          }
        }
      }
    }
    return assets;
  }

  /**
   * 将外部便携备份包中的 Base64 图片资产安全还原至应用沙箱目录（严格校验目录白名单）
   */
  restoreEmbeddedAssets(assets: EmbeddedMediaAsset[]): number {
    if (this.filesDir.length === 0 || assets.length === 0) {
      return 0;
    }
    this.ensureDirExists(`${this.filesDir}/${IMAGE_SUBDIR}`);
    this.ensureDirExists(`${this.filesDir}/${AVATAR_SUBDIR}`);

    const b64Helper: util.Base64Helper = new util.Base64Helper();
    let restoredCount: number = 0;

    for (let i = 0; i < assets.length; i++) {
      const asset: EmbeddedMediaAsset = assets[i];
      const normPath: string = normalizeSandboxRelativePath(asset.relativePath);
      if (!isSafeMediaRelativePath(normPath) || asset.base64Data.length === 0) {
        continue;
      }
      const destPath: string = `${this.filesDir}/${normPath}`;
      let file: fileIo.File | null = null;
      try {
        const decoded: Uint8Array = b64Helper.decodeSync(asset.base64Data);
        if (decoded.byteLength <= 0 || decoded.byteLength > MAX_SINGLE_EMBED_BYTES) {
          continue;
        }
        const exactBuf: ArrayBuffer = decoded.buffer.slice(
          decoded.byteOffset,
          decoded.byteOffset + decoded.byteLength
        );
        file = fileIo.openSync(
          destPath,
          fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC
        );
        fileIo.writeSync(file.fd, exactBuf);
        restoredCount += 1;
      } catch (err) {
        const error: BusinessError = err as BusinessError;
        hilog.warn(DOMAIN, TAG, 'restoreEmbeddedAssets skip %{public}s: %{public}s', normPath, error.message);
      } finally {
        if (file !== null) {
          try {
            fileIo.closeSync(file);
          } catch (_err) {
            // ignore close error
          }
        }
      }
    }
    return restoredCount;
  }

  /**
   * 通过系统安全 DocumentViewPicker 将完整离线备份包导出到系统「文件管理」任意位置（无需存储权限）
   */
  async saveTextToExternalDocument(
    context: common.UIAbilityContext,
    suggestedFileName: string,
    textContent: string
  ): Promise<ExternalFileSaveResult> {
    let targetUri: string = '';
    try {
      const saveOptions: picker.DocumentSaveOptions = new picker.DocumentSaveOptions();
      saveOptions.newFileNames = [suggestedFileName];
      saveOptions.fileSuffixChoices = ['.json'];

      const docPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
      const uris: Array<string> = await docPicker.save(saveOptions);
      if (uris.length === 0 || uris[0].length === 0) {
        return { status: 'cancelled', uri: '', message: '已取消导出' };
      }
      targetUri = uris[0];
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      const msg: string = error.message ?? '';
      if (msg.toLowerCase().includes('cancel')) {
        return { status: 'cancelled', uri: '', message: '已取消导出' };
      }
      hilog.error(DOMAIN, TAG, 'DocumentViewPicker.save failed: %{public}s', msg);
      return { status: 'error', uri: '', message: '拉起系统文件保存选择器失败' };
    }

    let file: fileIo.File | null = null;
    try {
      file = fileIo.openSync(targetUri, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
      fileIo.writeSync(file.fd, textContent);
      return { status: 'success', uri: targetUri, message: '导出成功' };
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'write external backup uri failed: %{public}s', error.message);
      return { status: 'error', uri: '', message: '写入外部备份文件失败' };
    } finally {
      if (file !== null) {
        try {
          fileIo.closeSync(file);
        } catch (_err) {
          // ignore close error
        }
      }
    }
  }

  /**
   * 通过系统安全 DocumentViewPicker 从「文件管理」选择外部备份文件并读取 UTF-8 内容
   */
  async pickAndReadExternalDocument(context: common.UIAbilityContext): Promise<ExternalFileReadResult> {
    let sourceUri: string = '';
    try {
      const selectOptions: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
      selectOptions.maxSelectNumber = 1;
      selectOptions.fileSuffixFilters = ['.json'];

      const docPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
      const uris: Array<string> = await docPicker.select(selectOptions);
      if (uris.length === 0 || uris[0].length === 0) {
        return { status: 'cancelled', content: '', message: '已取消导入' };
      }
      sourceUri = uris[0];
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      const msg: string = error.message ?? '';
      if (msg.toLowerCase().includes('cancel')) {
        return { status: 'cancelled', content: '', message: '已取消导入' };
      }
      hilog.error(DOMAIN, TAG, 'DocumentViewPicker.select failed: %{public}s', msg);
      return { status: 'error', content: '', message: '拉起系统文件选择器失败' };
    }

    let file: fileIo.File | null = null;
    try {
      file = fileIo.openSync(sourceUri, fileIo.OpenMode.READ_ONLY);
      const stat: fileIo.Stat = fileIo.statSync(file.fd);
      const fileSize: number = stat.size;
      if (fileSize <= 0) {
        return { status: 'error', content: '', message: '所选备份文件为空' };
      }
      if (fileSize > MAX_IMPORT_FILE_BYTES) {
        return { status: 'error', content: '', message: '备份文件超过 36MB 上限，无法读取' };
      }
      const bytes: Uint8Array = this.readFdAllBytes(file.fd, fileSize);
      const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
      const text: string = decoder.decodeToString(bytes);
      return { status: 'success', content: text, message: '读取成功' };
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'read external backup uri failed: %{public}s', error.message);
      return { status: 'error', content: '', message: '读取外部备份文件失败' };
    } finally {
      if (file !== null) {
        try {
          fileIo.closeSync(file);
        } catch (_err) {
          // ignore close error
        }
      }
    }
  }

  private readFdAllBytes(fd: number, expectedSize: number): Uint8Array {
    const output: Uint8Array = new Uint8Array(expectedSize);
    const chunkSize: number = Math.min(65536, expectedSize);
    const chunkBuf: ArrayBuffer = new ArrayBuffer(chunkSize);
    let totalRead: number = 0;
    try {
      while (totalRead < expectedSize) {
        const toRead: number = Math.min(chunkSize, expectedSize - totalRead);
        const readLen: number = fileIo.readSync(fd, chunkBuf, {
          offset: totalRead,
          length: toRead
        });
        if (readLen <= 0) {
          break;
        }
        output.set(new Uint8Array(chunkBuf, 0, readLen), totalRead);
        totalRead += readLen;
      }
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'readFdAllBytes warning: %{public}s', error.message);
    }
    return totalRead === expectedSize ? output : output.slice(0, totalRead);
  }
}
