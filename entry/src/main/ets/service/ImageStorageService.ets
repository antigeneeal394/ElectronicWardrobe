import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';

const DOMAIN: number = 0x1004;
const TAG: string = 'ImageStorageService';
const IMAGE_SUBDIR: string = 'clothing_images';
const AVATAR_SUBDIR: string = 'avatar';
const BACKUP_SUBDIR: string = 'backups';

/**
 * 本地离线图片与备份文件管理服务：
 * - 通过系统安全 PhotoViewPicker 选图/拍照（无需申请敏感存储权限）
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
}
