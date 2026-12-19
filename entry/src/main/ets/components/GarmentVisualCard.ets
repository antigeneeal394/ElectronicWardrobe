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
 * - 自动抠图后的透明 PNG 采用柔光画室底衬 + ImageFit.Contain 完整展现版型轮廓（不裁切袖口与下摆）
 * - 未抠图原图采用 ImageFit.Cover 铺满展示
 * - 无照片时渲染基于衣物真实色系与品类的精致矢量色卡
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
      if (this.getDisplayImageUri().length > 0 && this.item.isCutout) {
        // 自动抠图透明 PNG 专属展台卡片：完整呈现整件衣物轮廓
        Stack({ alignContent: Alignment.TopStart }) {
          Column() {
            Image(this.getDisplayImageUri())
              .width('100%')
              .height('100%')
              .objectFit(ImageFit.Contain)
          }
          .width('100%')
          .height(this.cardHeight)
          .padding(this.compact ? 4 : 7)
          .borderRadius(12)
          .linearGradient({
            direction: GradientDirection.Bottom,
            colors: [
              ['#FDFBF7', 0.0],
              ['#F0EAE0', 1.0]
            ]
          })
          .border({ width: 1, color: '#ECE5DA' })

          if (!this.compact) {
            Text('✨')
              .fontSize(10)
              .padding({ left: 5, right: 5, top: 2, bottom: 2 })
              .backgroundColor('#FFFFFFDD')
              .borderRadius(8)
              .margin({ top: 6, left: 6 })
          }
        }
        .width('100%')
        .height(this.cardHeight)
      } else if (this.getDisplayImageUri().length > 0) {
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
            Row()
              .width(9)
              .height(9)
              .borderRadius(4.5)
              .backgroundColor(this.getColor().hex)
              .border({ width: 1, color: '#00000022' })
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
