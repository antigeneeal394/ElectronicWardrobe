import {
  BODY_STYLE_LIST,
  BodyStyle,
  BodyStyleMeta,
  clampFaceOffsetY,
  clampFaceScale,
  getBodyStyleMeta,
  getStageBackdropMeta,
  STAGE_BACKDROP_LIST,
  StageBackdrop,
  StageBackdropMeta,
  UserAvatarProfile
} from '../model/AvatarModels';
import { CutoutOutcome, CutoutService } from '../service/CutoutService';
import { ImageStorageService } from '../service/ImageStorageService';

/**
 * 真人头像上传、端侧离线自动抠脸与试衣模特定制弹窗：
 * - 上传真人正面照，自动检测人脸并抠出头像（保留发型脸庞，切除原图背景与衣领）
 * - 支持头像大小缩放、上下位置微调、身形比例与试衣镜氛围背景设置
 */
@Component
export struct AvatarStudioSheet {
  @Prop currentProfile: UserAvatarProfile = new UserAvatarProfile();
  @Prop @Watch('syncAvatarState') sessionId: number = 0;

  onSave: (profile: UserAvatarProfile) => void = () => {};
  onCancel: () => void = () => {};

  @State faceCutoutPath: string = '';
  @State rawPortraitPath: string = '';
  @State faceScale: number = 1.0;
  @State faceOffsetY: number = 0;
  @State cutoutTolerance: number = 36;
  @State cutoutEngine: string = '';
  @State bodyStyle: BodyStyle = BodyStyle.STANDARD;
  @State backdrop: StageBackdrop = StageBackdrop.WARM_STUDIO;
  @State isProcessing: boolean = false;
  @State statusTip: string = '';

  aboutToAppear(): void {
    this.syncAvatarState();
  }

  syncAvatarState(): void {
    this.faceCutoutPath = this.currentProfile.faceCutoutPath;
    this.rawPortraitPath = this.currentProfile.rawPortraitPath;
    this.faceScale = clampFaceScale(this.currentProfile.faceScale);
    this.faceOffsetY = clampFaceOffsetY(this.currentProfile.faceOffsetY);
    this.cutoutTolerance = Math.round(Math.max(18, Math.min(65, this.currentProfile.cutoutTolerance)));
    this.cutoutEngine = this.currentProfile.cutoutEngine;
    this.bodyStyle = this.currentProfile.bodyStyle;
    this.backdrop = this.currentProfile.backdrop;
    this.isProcessing = false;
    this.statusTip = '';
  }

  private getFaceDisplayUri(): string {
    if (this.faceCutoutPath.length === 0) {
      return '';
    }
    return ImageStorageService.getInstance().resolveDisplayUri(this.faceCutoutPath);
  }

  private cleanupSessionTempPath(candidatePath: string): void {
    if (candidatePath.length === 0) {
      return;
    }
    if (candidatePath === this.currentProfile.faceCutoutPath || candidatePath === this.currentProfile.rawPortraitPath) {
      return;
    }
    ImageStorageService.getInstance().deleteClothingImage(candidatePath);
  }

  private async handlePickAndCutoutFace(): Promise<void> {
    if (this.isProcessing) {
      return;
    }
    this.isProcessing = true;
    this.statusTip = '正在端侧离线识别人脸并自动抠出头像...';
    const outcome: CutoutOutcome = await CutoutService.getInstance().pickAndCutoutFace(this.cutoutTolerance);
    this.isProcessing = false;
    if (outcome.rawPath.length === 0) {
      this.statusTip = '';
      return;
    }
    const prevRaw: string = this.rawPortraitPath;
    const prevFace: string = this.faceCutoutPath;
    this.rawPortraitPath = outcome.rawPath;
    if (outcome.success && outcome.outputPath.length > 0) {
      this.faceCutoutPath = outcome.outputPath;
      this.cutoutEngine = outcome.engine;
      this.faceScale = 1.0;
      this.faceOffsetY = 0;
    }
    if (prevRaw !== this.rawPortraitPath && prevRaw !== this.faceCutoutPath) {
      this.cleanupSessionTempPath(prevRaw);
    }
    if (prevFace !== this.rawPortraitPath && prevFace !== this.faceCutoutPath) {
      this.cleanupSessionTempPath(prevFace);
    }
    this.statusTip = outcome.message;
  }

  private async handleReCutoutFace(): Promise<void> {
    if (this.isProcessing || this.rawPortraitPath.length === 0) {
      return;
    }
    this.isProcessing = true;
    this.statusTip = '正在按新容差重新抠脸...';
    const outcome: CutoutOutcome = await CutoutService.getInstance().extractFaceCutout(
      this.rawPortraitPath,
      this.cutoutTolerance
    );
    this.isProcessing = false;
    if (outcome.success && outcome.outputPath.length > 0) {
      const prevFace: string = this.faceCutoutPath;
      this.faceCutoutPath = outcome.outputPath;
      this.cutoutEngine = outcome.engine;
      if (prevFace !== this.faceCutoutPath && prevFace !== this.rawPortraitPath) {
        this.cleanupSessionTempPath(prevFace);
      }
    }
    this.statusTip = outcome.message;
  }

  private handleClearAvatar(): void {
    this.faceCutoutPath = '';
    this.rawPortraitPath = '';
    this.cutoutEngine = '';
    this.faceScale = 1.0;
    this.faceOffsetY = 0;
    this.statusTip = '已恢复默认试衣模特轮廓';
  }

  private handleSaveProfile(): void {
    const next = new UserAvatarProfile();
    next.faceCutoutPath = this.faceCutoutPath;
    next.rawPortraitPath = this.rawPortraitPath;
    next.faceScale = clampFaceScale(this.faceScale);
    next.faceOffsetY = clampFaceOffsetY(this.faceOffsetY);
    next.cutoutTolerance = this.cutoutTolerance;
    next.cutoutEngine = this.cutoutEngine;
    next.bodyStyle = this.bodyStyle;
    next.backdrop = this.backdrop;
    next.updatedAt = Date.now();
    this.onSave(next);
  }

  build() {
    Column() {
      // 顶部栏
      Row() {
        Button('取消')
          .fontSize(14)
          .fontColor('#6E6A63')
          .backgroundColor(Color.Transparent)
          .onClick(() => this.onCancel())

        Text('真人头像与试衣模特')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor('#1F1D1A')
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .maxLines(1)

        Button('保存应用')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .backgroundColor('#C86D51')
          .borderRadius(18)
          .height(34)
          .padding({ left: 14, right: 14 })
          .onClick(() => this.handleSaveProfile())
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Center)
      .padding({ left: 16, right: 16, top: 12, bottom: 10 })
      .border({ width: { bottom: 0.5 }, color: '#ECE8E1' })

      Scroll() {
        Column({ space: 14 }) {
          // 1. 实时抠脸与试衣模特预览窗
          Column({ space: 8 }) {
            Stack({ alignContent: Alignment.TopEnd }) {
              Column() {
                // 头部与抠出人脸叠加区
                Stack({ alignContent: Alignment.Center }) {
                  if (this.getFaceDisplayUri().length > 0) {
                    Image(this.getFaceDisplayUri())
                      .width(Math.round(88 * this.faceScale))
                      .height(Math.round(104 * this.faceScale))
                      .objectFit(ImageFit.Contain)
                      .translate({ x: 0, y: this.faceOffsetY })
                  } else {
                    Column({ space: 4 }) {
                      Text('👩')
                        .fontSize(36)
                      Text('点击下方上传真人照')
                        .fontSize(10)
                        .fontColor('#8A847B')
                    }
                    .width(90)
                    .height(102)
                    .justifyContent(FlexAlign.Center)
                    .backgroundColor('#FFFFFFBB')
                    .borderRadius(48)
                    .border({ width: 1.2, color: '#D6CEC2', style: BorderStyle.Dashed })
                  }
                }
                .height(126)
                .width('100%')
                .zIndex(2)

                // 颈部与肩部人台示意轮廓
                Column()
                  .width(24)
                  .height(14)
                  .backgroundColor('#E7DDD0')
                  .borderRadius(6)
                  .margin({ top: -10 })

                Column({ space: 4 }) {
                  Text('衣物搭配示意区')
                    .fontSize(11)
                    .fontColor('#8A847B')
                  Text(`身形：${getBodyStyleMeta(this.bodyStyle).label}`)
                    .fontSize(10)
                    .fontColor('#A39B8F')
                }
                .width(getBodyStyleMeta(this.bodyStyle).shoulderWidth)
                .height(66)
                .justifyContent(FlexAlign.Center)
                .backgroundColor('#FFFFFFB8')
                .borderRadius({ topLeft: 32, topRight: 32, bottomLeft: 16, bottomRight: 16 })
                .border({ width: 1, color: '#E6DDD0' })
              }
              .width('100%')
              .padding({ top: 14, bottom: 16 })
              .alignItems(HorizontalAlign.Center)
              .borderRadius(18)
              .linearGradient({
                direction: GradientDirection.Bottom,
                colors: [
                  [getStageBackdropMeta(this.backdrop).bgStart, 0.0],
                  [getStageBackdropMeta(this.backdrop).bgEnd, 1.0]
                ]
              })
              .border({ width: 1, color: '#EAE3D8' })

              if (this.faceCutoutPath.length > 0) {
                Text(this.cutoutEngine === 'core_vision' ? '✨ 端侧AI已抠脸' : '✨ 本地已抠脸')
                  .fontSize(10)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#2B7A67')
                  .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                  .backgroundColor('#E6F5F0EE')
                  .borderRadius(10)
                  .margin({ top: 10, right: 10 })
              }
            }
            .width('100%')

            if (this.statusTip.length > 0) {
              Text(this.statusTip)
                .fontSize(12)
                .fontColor(this.isProcessing ? '#C86D51' : '#2B7A67')
                .width('100%')
                .padding({ left: 10, right: 10, top: 7, bottom: 7 })
                .backgroundColor(this.isProcessing ? '#FCECE7' : '#EBF6F2')
                .borderRadius(10)
            }

            // 上传与重抠操作按钮
            Row({ space: 8 }) {
              Button(
                this.isProcessing
                  ? '正在离线抠脸...'
                  : (this.rawPortraitPath.length > 0 ? '📷 换一张照' : '📷 上传真人照并自动抠脸'),
                { type: ButtonType.Normal }
              )
                .layoutWeight(1)
                .height(42)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor('#FFFFFF')
                .backgroundColor('#C86D51')
                .borderRadius(12)
                .enabled(!this.isProcessing)
                .onClick(() => {
                  this.handlePickAndCutoutFace();
                })

              if (this.rawPortraitPath.length > 0) {
                Button('🔄 重抠', { type: ButtonType.Normal })
                  .height(42)
                  .fontSize(12)
                  .fontColor('#3D3A35')
                  .backgroundColor('#EFECE6')
                  .borderRadius(12)
                  .padding({ left: 12, right: 12 })
                  .enabled(!this.isProcessing)
                  .onClick(() => {
                    this.handleReCutoutFace();
                  })
              }

              if (this.faceCutoutPath.length > 0) {
                Button('清除', { type: ButtonType.Normal })
                  .height(42)
                  .fontSize(12)
                  .fontColor('#C4473A')
                  .backgroundColor('#FDECEB')
                  .borderRadius(12)
                  .padding({ left: 12, right: 12 })
                  .enabled(!this.isProcessing)
                  .onClick(() => {
                    this.handleClearAvatar();
                  })
              }
            }
            .width('100%')
          }
          .width('100%')
          .padding(14)
          .backgroundColor('#FFFFFF')
          .borderRadius(16)

          // 2. 头像大小与贴合位置微调
          Column({ space: 12 }) {
            Text('头像贴合与抠图微调')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor('#1F1D1A')
              .width('100%')

            Row() {
              Text('头像缩放比例')
                .fontSize(12)
                .fontColor('#4E4A44')
              Text(`${Math.round(this.faceScale * 100)}%`)
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor('#C86D51')
            }
            .width('100%')
            .justifyContent(FlexAlign.SpaceBetween)

            Slider({ value: this.faceScale * 100, min: 80, max: 130, step: 5, style: SliderStyle.OutSet })
              .selectedColor('#C86D51')
              .onChange((val: number) => {
                this.faceScale = clampFaceScale(val / 100.0);
              })

            Row() {
              Text('上下贴合位置')
                .fontSize(12)
                .fontColor('#4E4A44')
              Text(`${this.faceOffsetY > 0 ? '+' : ''}${this.faceOffsetY} vp`)
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor('#3D3A35')
            }
            .width('100%')
            .justifyContent(FlexAlign.SpaceBetween)

            Slider({ value: this.faceOffsetY, min: -16, max: 16, step: 1, style: SliderStyle.OutSet })
              .selectedColor('#4A8B7C')
              .onChange((val: number) => {
                this.faceOffsetY = clampFaceOffsetY(val);
              })

            Row() {
              Text('背景去噪容差（点击「重抠」生效）')
                .fontSize(12)
                .fontColor('#4E4A44')
                .layoutWeight(1)
              Text(`${this.cutoutTolerance}`)
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor('#3D3A35')
            }
            .width('100%')
            .justifyContent(FlexAlign.SpaceBetween)

            Slider({ value: this.cutoutTolerance, min: 18, max: 65, step: 2, style: SliderStyle.OutSet })
              .selectedColor('#5E5A53')
              .onChange((val: number) => {
                this.cutoutTolerance = Math.round(val);
              })
          }
          .width('100%')
          .padding(14)
          .backgroundColor('#FFFFFF')
          .borderRadius(16)

          // 3. 模特身形比例与试衣镜背景
          Column({ space: 12 }) {
            Text('试衣模特身形比例')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor('#1F1D1A')
              .width('100%')

            Row({ space: 8 }) {
              ForEach(BODY_STYLE_LIST, (meta: BodyStyleMeta) => {
                Text(meta.label)
                  .layoutWeight(1)
                  .textAlign(TextAlign.Center)
                  .fontSize(12)
                  .fontWeight(this.bodyStyle === meta.style ? FontWeight.Bold : FontWeight.Normal)
                  .fontColor(this.bodyStyle === meta.style ? '#FFFFFF' : '#4E4A44')
                  .padding({ top: 9, bottom: 9 })
                  .backgroundColor(this.bodyStyle === meta.style ? '#2F2C28' : '#F4F1EA')
                  .borderRadius(12)
                  .onClick(() => {
                    this.bodyStyle = meta.style;
                  })
              }, (meta: BodyStyleMeta) => `${meta.style}_${this.bodyStyle === meta.style ? 1 : 0}`)
            }
            .width('100%')

            Text('试衣镜氛围背景')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor('#1F1D1A')
              .width('100%')
              .margin({ top: 4 })

            Row({ space: 8 }) {
              ForEach(STAGE_BACKDROP_LIST, (bg: StageBackdropMeta) => {
                Column({ space: 4 }) {
                  Row()
                    .width(28)
                    .height(14)
                    .borderRadius(7)
                    .linearGradient({
                      direction: GradientDirection.Right,
                      colors: [[bg.bgStart, 0.0], [bg.bgEnd, 1.0]]
                    })
                    .border({ width: 1, color: '#D8D1C6' })
                  Text(bg.label)
                    .fontSize(11)
                    .fontWeight(this.backdrop === bg.backdrop ? FontWeight.Bold : FontWeight.Normal)
                    .fontColor(this.backdrop === bg.backdrop ? '#C86D51' : '#57534C')
                }
                .layoutWeight(1)
                .padding({ top: 8, bottom: 8 })
                .backgroundColor(this.backdrop === bg.backdrop ? '#FCECE7' : '#F7F5F0')
                .borderRadius(12)
                .border({ width: 1, color: this.backdrop === bg.backdrop ? '#C86D51' : '#ECE7DF' })
                .onClick(() => {
                  this.backdrop = bg.backdrop;
                })
              }, (bg: StageBackdropMeta) => `${bg.backdrop}_${this.backdrop === bg.backdrop ? 1 : 0}`)
            }
            .width('100%')
          }
          .width('100%')
          .padding(14)
          .backgroundColor('#FFFFFF')
          .borderRadius(16)

          Text('🔒 隐私说明：人脸识别与主体抠图全程在本机端侧离线完成，照片与透明抠图仅存入应用私有沙箱，绝不上传任何云端服务器。')
            .fontSize(11)
            .fontColor('#8A847B')
            .lineHeight(16)
            .width('100%')
            .padding({ left: 4, right: 4 })

          Blank().height(20)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 14, bottom: 20 })
      }
      .layoutWeight(1)
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F6F5F1')
  }
}
