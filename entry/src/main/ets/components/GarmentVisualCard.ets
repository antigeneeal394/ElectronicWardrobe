import {
  ClothingItem,
  ColorMeta,
  formatWarmth,
  getCategoryMeta,
  getColorMeta,
  getWarmthLevelInfo,
  WarmthLevelInfo
} from '../model/ClothingModels';
import { ImageStorageService } from '../service/ImageStorageService';

/**
 * 衣物视觉缩略卡片：
 * - 有本地沙箱照片时直接离线渲染照片
 * - 无照片时渲染基于衣物真实色系与品类的精致卡片，确保零图片也能直观搭配
 */
@Component
export struct GarmentVisualCard {
  @Prop item: ClothingItem = new ClothingItem();
  @Prop cardHeight: number = 112;
  @Prop compact: boolean = false;

  private getDisplayImageUri(): string {
    if (this.item.imagePath.length === 0) {
      return '';
    }
    return ImageStorageService.getInstance().resolveDisplayUri(this.item.imagePath);
  }

  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      if (this.getDisplayImageUri().length > 0) {
        Image(this.getDisplayImageUri())
          .width('100%')
          .height(this.cardHeight)
          .objectFit(ImageFit.Cover)
          .borderRadius(12)
      } else {
        Column() {
          Text(getCategoryMeta(this.item.category).iconText)
            .fontSize(this.compact ? 24 : 34)
            .margin({ bottom: this.compact ? 2 : 6 })

          Row({ space: 4 }) {
            Circle({ width: 9, height: 9 })
              .fill(this.getColor().hex)
              .stroke('#00000022')
              .strokeWidth(1)
            Text(this.getColor().label)
              .fontSize(this.compact ? 10 : 11)
              .fontColor('#4D4943')
              .maxLines(1)
          }
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .backgroundColor('#FFFFFFCC')
          .borderRadius(99)
        }
        .width('100%')
        .height(this.cardHeight)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .borderRadius(12)
        .linearGradient({
          direction: GradientDirection.RightBottom,
          colors: [
            [this.getColor().lightHex, 0.0],
            ['#FAF8F4', 1.0]
          ]
        })
        .border({ width: 1, color: '#ECE7DF' })
      }

      // 右上角醒目保暖度数值角标
      Row({ space: 2 }) {
        Text('🔥')
          .fontSize(this.compact ? 9 : 10)
        Text(formatWarmth(this.item.warmthValue))
          .fontSize(this.compact ? 10 : 11)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.getWarmthInfo().badgeColor)
      }
      .padding({ left: 6, right: 6, top: 2, bottom: 2 })
      .backgroundColor('#FFFFFFEE')
      .borderRadius(99)
      .border({ width: 0.8, color: this.getWarmthInfo().badgeBg })
      .margin({ top: 6, right: 6 })
    }
    .width('100%')
    .height(this.cardHeight)
  }

  private getColor(): ColorMeta {
    return getColorMeta(this.item.color);
  }

  private getWarmthInfo(): WarmthLevelInfo {
    return getWarmthLevelInfo(this.item.warmthValue);
  }
}
