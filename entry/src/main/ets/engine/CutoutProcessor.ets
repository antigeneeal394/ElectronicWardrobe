/**
 * 纯 ArkTS 离线图像抠图几何与像素处理引擎：
 * - 计算高分辨率照片的安全解码缩放尺寸（低内存、零 OOM）
 * - 基于人脸检测框精准扩展出含发型与下颌线的人头裁剪区（自动切除原照片衣领/肩膀）
 * - 对人像前景应用平滑下颌淡出蒙版或羽化椭圆抠脸蒙版
 * - 在模拟器/非端侧 AI 环境下提供边缘种子泛洪去背景 + 边缘羽化兜底算法
 * - 自动裁去透明白边，让抠出衣物与头像在试衣台和卡片中居中饱满呈现
 */

export interface PixelSize {
  width: number;
  height: number;
}

export interface PixelRect {
  x: number;
  y: number;
  width: number;
  height: number;
}

export interface BackgroundRemovalResult {
  applied: boolean;
  removedRatio: number;
  bounds: PixelRect;
}

interface ColorSample {
  r: number;
  g: number;
  b: number;
}

/**
 * 将高分辨率原图等比缩放到 maxSide 以内，兼顾端侧抠图精度与内存安全
 */
export function computeTargetDecodeSize(srcWidth: number, srcHeight: number, maxSide: number): PixelSize {
  const safeW: number = Math.max(1, Math.round(srcWidth));
  const safeH: number = Math.max(1, Math.round(srcHeight));
  const limit: number = Math.max(64, Math.round(maxSide));
  const longest: number = Math.max(safeW, safeH);
  if (longest <= limit) {
    return { width: safeW, height: safeH };
  }
  const scale: number = limit / longest;
  return {
    width: Math.max(1, Math.round(safeW * scale)),
    height: Math.max(1, Math.round(safeH * scale))
  };
}

/**
 * 根据人脸检测框计算包含完整发型、双耳与下颌线（同时裁去原衣物肩颈）的裁剪矩形；
 * 当未检测到人脸框时退化为标准上中人像裁框。
 */
export function computeFaceCropRect(
  imgWidth: number,
  imgHeight: number,
  faceLeft: number,
  faceTop: number,
  faceWidth: number,
  faceHeight: number,
  hasFace: boolean
): PixelRect {
  const safeW: number = Math.max(16, Math.round(imgWidth));
  const safeH: number = Math.max(16, Math.round(imgHeight));

  if (!hasFace || faceWidth <= 4 || faceHeight <= 4) {
    const cropW: number = Math.max(16, Math.round(safeW * 0.64));
    const cropH: number = Math.max(16, Math.round(safeH * 0.68));
    const cropX: number = Math.max(0, Math.round((safeW - cropW) / 2));
    const cropY: number = Math.max(0, Math.round(safeH * 0.06));
    return clampRectToBounds(cropX, cropY, cropW, cropH, safeW, safeH);
  }

  // 向上保留头发/刘海 (+56%)，左右保留发丝/双耳 (+36%)，向下保留下巴并避开原衣领 (+24%)
  const rawLeft: number = Math.round(faceLeft - faceWidth * 0.36);
  const rawRight: number = Math.round(faceLeft + faceWidth * 1.36);
  const rawTop: number = Math.round(faceTop - faceHeight * 0.56);
  const rawBottom: number = Math.round(faceTop + faceHeight * 1.24);

  return clampRectToBounds(
    rawLeft,
    rawTop,
    rawRight - rawLeft,
    rawBottom - rawTop,
    safeW,
    safeH
  );
}

function clampRectToBounds(
  x: number,
  y: number,
  w: number,
  h: number,
  maxW: number,
  maxH: number
): PixelRect {
  const clampedX: number = Math.max(0, Math.min(maxW - 1, Math.round(x)));
  const clampedY: number = Math.max(0, Math.min(maxH - 1, Math.round(y)));
  const clampedW: number = Math.max(1, Math.min(maxW - clampedX, Math.round(w)));
  const clampedH: number = Math.max(1, Math.min(maxH - clampedY, Math.round(h)));
  return {
    x: clampedX,
    y: clampedY,
    width: clampedW,
    height: clampedH
  };
}

/**
 * 将原图坐标系下的人脸裁剪矩形映射到主体分割子图坐标系：
 * - 若分割返回的 foregroundImage 与原图同尺寸，直接裁剪到目标边界
 * - 若 foregroundImage 已按 subjectRectangle 裁切，则按 subjectRectangle 左上角偏移平移后再安全钳制
 */
export function translateCropRectToSubImage(
  cropRect: PixelRect,
  srcWidth: number,
  srcHeight: number,
  subWidth: number,
  subHeight: number,
  subOffsetX: number,
  subOffsetY: number
): PixelRect {
  const safeSubW: number = Math.max(1, Math.round(subWidth));
  const safeSubH: number = Math.max(1, Math.round(subHeight));
  const isFullCanvas: boolean = Math.abs(safeSubW - srcWidth) <= 2 && Math.abs(safeSubH - srcHeight) <= 2;
  if (isFullCanvas) {
    return clampRectToBounds(cropRect.x, cropRect.y, cropRect.width, cropRect.height, safeSubW, safeSubH);
  }
  const shiftedLeft: number = cropRect.x - subOffsetX;
  const shiftedTop: number = cropRect.y - subOffsetY;
  const shiftedRight: number = cropRect.x + cropRect.width - subOffsetX;
  const shiftedBottom: number = cropRect.y + cropRect.height - subOffsetY;

  const interLeft: number = Math.max(0, Math.min(safeSubW - 1, Math.round(shiftedLeft)));
  const interTop: number = Math.max(0, Math.min(safeSubH - 1, Math.round(shiftedTop)));
  const interRight: number = Math.max(interLeft + 1, Math.min(safeSubW, Math.round(shiftedRight)));
  const interBottom: number = Math.max(interTop + 1, Math.min(safeSubH, Math.round(shiftedBottom)));

  const interW: number = interRight - interLeft;
  const interH: number = interBottom - interTop;
  // 若交集异常偏小（例如极端侧身/偏移），退化为子图上中头像区，防止裁出黑边或极小碎片
  if (interW < Math.min(24, safeSubW * 0.25) || interH < Math.min(24, safeSubH * 0.25)) {
    return clampRectToBounds(
      Math.round(safeSubW * 0.12),
      0,
      Math.round(safeSubW * 0.76),
      Math.round(safeSubH * 0.65),
      safeSubW,
      safeSubH
    );
  }
  return {
    x: interLeft,
    y: interTop,
    width: interW,
    height: interH
  };
}

/**
 * 抠脸蒙版处理（原地修改像素缓冲区 Alpha 通道，兼容 RGBA_8888 / BGRA_8888，Alpha 恒在第 3 字节）：
 * - hasCoreVisionAlpha = true：保留端侧 AI 主体分割出的精致发丝边缘，仅在下颌/颈部下方平滑淡出原衣物肩领；
 * - hasCoreVisionAlpha = false：先柔和消除四角背景，再施加自然头型椭圆羽化蒙版，确保零依赖环境也能干净抠脸。
 */
export function applyHeadAndChinMaskRgba(
  rgba: Uint8Array,
  width: number,
  height: number,
  hasCoreVisionAlpha: boolean,
  tolerance: number
): PixelRect {
  const w: number = Math.max(1, Math.round(width));
  const h: number = Math.max(1, Math.round(height));
  if (rgba.length < w * h * 4) {
    return { x: 0, y: 0, width: w, height: h };
  }

  if (!hasCoreVisionAlpha) {
    // 先做温和纯色背景剥离，再套用柔和头像椭圆羽化
    removeSolidBackgroundRgba(rgba, w, h, Math.max(16, Math.min(55, tolerance)));
    const cx: number = w * 0.5;
    const cy: number = h * 0.48;
    const rx: number = w * 0.43;
    const ry: number = h * 0.46;

    for (let y = 0; y < h; y++) {
      const dy: number = (y - cy) / ry;
      const dy2: number = dy * dy;
      for (let x = 0; x < w; x++) {
        const dx: number = (x - cx) / rx;
        const dist: number = Math.sqrt(dx * dx + dy2);
        const alphaIdx: number = (y * w + x) * 4 + 3;
        const curAlpha: number = rgba[alphaIdx];
        if (curAlpha === 0) {
          continue;
        }
        if (dist >= 1.02) {
          rgba[alphaIdx] = 0;
        } else if (dist > 0.86) {
          const t: number = (1.02 - dist) / 0.16;
          const smooth: number = t * t * (3.0 - 2.0 * t);
          rgba[alphaIdx] = Math.round(curAlpha * smooth);
        }
      }
    }
    return computeOpaqueBoundingBox(rgba, w, h, 16, 0.02);
  }

  // CoreVision 主体分割已去掉背景发丝：只需把底部原照片肩膀/衣领沿下颌弧线干净淡出
  const chinCutStartY: number = h * 0.72;
  const cx: number = w * 0.5;
  const cy: number = h * 0.52;
  const jawRx: number = w * 0.37;
  const jawRy: number = h * 0.44;

  for (let y = Math.floor(chinCutStartY); y < h; y++) {
    const dy: number = (y - cy) / jawRy;
    const dy2: number = dy * dy;
    for (let x = 0; x < w; x++) {
      const alphaIdx: number = (y * w + x) * 4 + 3;
      const curAlpha: number = rgba[alphaIdx];
      if (curAlpha === 0) {
        continue;
      }
      const dx: number = (x - cx) / jawRx;
      const dist: number = Math.sqrt(dx * dx + dy2);
      if (dist >= 1.0) {
        rgba[alphaIdx] = 0;
      } else if (dist > 0.84) {
        const t: number = (1.0 - dist) / 0.16;
        const smooth: number = t * t * (3.0 - 2.0 * t);
        rgba[alphaIdx] = Math.round(curAlpha * smooth);
      }
    }
  }

  return computeOpaqueBoundingBox(rgba, w, h, 16, 0.02);
}

/**
 * 离线纯色/浅色背景智能剥离（用于模拟器/无端侧分割能力设备或平拍衣物微调）：
 * - 从四边采样代表背景色（最多 2 个聚类，兼容轻微光照渐变）
 * - 4 邻域非递归 BFS 从边缘向内剥离连通背景，保留衣物主体内部同色高光/印花不被挖空
 * - 对前景外边缘执行 1px 平滑抗锯齿羽化
 */
export function removeSolidBackgroundRgba(
  rgba: Uint8Array,
  width: number,
  height: number,
  tolerance: number
): BackgroundRemovalResult {
  const w: number = Math.max(1, Math.round(width));
  const h: number = Math.max(1, Math.round(height));
  const totalPixels: number = w * h;
  const fullRect: PixelRect = { x: 0, y: 0, width: w, height: h };
  if (rgba.length < totalPixels * 4 || totalPixels < 16) {
    return { applied: false, removedRatio: 0, bounds: fullRect };
  }

  const bgPalette: ColorSample[] = sampleBorderPalette(rgba, w, h);
  if (bgPalette.length === 0) {
    return { applied: false, removedRatio: 0, bounds: fullRect };
  }

  const clampedTol: number = Math.max(12, Math.min(80, tolerance));
  let mask: Uint8Array = runBorderFloodFill(rgba, w, h, bgPalette, clampedTol);
  let removedCount: number = countMaskOnes(mask);
  let removedRatio: number = removedCount / totalPixels;

  // 安全保护：若浅色衣物与浅背景接近导致误删 > 90%，自动收紧容差重跑一次
  if (removedRatio > 0.90) {
    mask = runBorderFloodFill(rgba, w, h, bgPalette, Math.max(10, clampedTol * 0.52));
    removedCount = countMaskOnes(mask);
    removedRatio = removedCount / totalPixels;
  }

  // 若仍删除过少 (< 2%) 或过多 (> 92%)，保持原图不破坏画面
  if (removedRatio < 0.02 || removedRatio > 0.92) {
    return { applied: false, removedRatio: 0, bounds: fullRect };
  }

  // 写入透明通道并对紧贴背景的前景边缘像素做柔和半透明羽化
  for (let i = 0; i < totalPixels; i++) {
    if (mask[i] === 1) {
      rgba[i * 4 + 3] = 0;
    }
  }

  for (let y = 1; y < h - 1; y++) {
    for (let x = 1; x < w - 1; x++) {
      const idx: number = y * w + x;
      if (mask[idx] === 1) {
        continue;
      }
      let bgNeighbors: number = 0;
      if (mask[idx - 1] === 1) bgNeighbors += 1;
      if (mask[idx + 1] === 1) bgNeighbors += 1;
      if (mask[idx - w] === 1) bgNeighbors += 1;
      if (mask[idx + w] === 1) bgNeighbors += 1;
      if (bgNeighbors > 0) {
        const pIdx: number = idx * 4;
        const dist: number = minColorDistance(rgba[pIdx], rgba[pIdx + 1], rgba[pIdx + 2], bgPalette);
        if (dist < clampedTol * 1.45) {
          const factor: number = Math.max(0.25, Math.min(0.88, (dist - clampedTol * 0.65) / (clampedTol * 0.85)));
          rgba[pIdx + 3] = Math.round(rgba[pIdx + 3] * factor);
        } else if (bgNeighbors >= 3) {
          rgba[pIdx + 3] = Math.round(rgba[pIdx + 3] * 0.55);
        }
      }
    }
  }

  const bounds: PixelRect = computeOpaqueBoundingBox(rgba, w, h, 20, 0.04);
  return {
    applied: true,
    removedRatio: Math.round(removedRatio * 1000) / 1000,
    bounds: bounds
  };
}

function sampleBorderPalette(rgba: Uint8Array, w: number, h: number): ColorSample[] {
  const samples: ColorSample[] = [];
  const stepX: number = Math.max(1, Math.floor(w / 10));
  const stepY: number = Math.max(1, Math.floor(h / 10));

  for (let x = 0; x < w; x += stepX) {
    pushOpaqueSample(samples, rgba, x, 0, w);
    pushOpaqueSample(samples, rgba, x, h - 1, w);
  }
  for (let y = 0; y < h; y += stepY) {
    pushOpaqueSample(samples, rgba, 0, y, w);
    pushOpaqueSample(samples, rgba, w - 1, y, w);
  }
  if (samples.length === 0) {
    return [];
  }

  // 聚类为最多 2 个代表背景色，应对左右受光不均
  const primary: ColorSample = averageSamples(samples);
  const secondaryBucket: ColorSample[] = [];
  const primaryBucket: ColorSample[] = [];
  for (let i = 0; i < samples.length; i++) {
    const s: ColorSample = samples[i];
    if (colorDistance(s.r, s.g, s.b, primary.r, primary.g, primary.b) > 28) {
      secondaryBucket.push(s);
    } else {
      primaryBucket.push(s);
    }
  }

  const palette: ColorSample[] = [];
  if (primaryBucket.length > 0) {
    palette.push(averageSamples(primaryBucket));
  } else {
    palette.push(primary);
  }
  if (secondaryBucket.length >= 4) {
    palette.push(averageSamples(secondaryBucket));
  }
  return palette;
}

function pushOpaqueSample(out: ColorSample[], rgba: Uint8Array, x: number, y: number, w: number): void {
  const pIdx: number = (y * w + x) * 4;
  if (rgba[pIdx + 3] > 200) {
    out.push({ r: rgba[pIdx], g: rgba[pIdx + 1], b: rgba[pIdx + 2] });
  }
}

function averageSamples(list: ColorSample[]): ColorSample {
  let sr: number = 0;
  let sg: number = 0;
  let sb: number = 0;
  for (let i = 0; i < list.length; i++) {
    sr += list[i].r;
    sg += list[i].g;
    sb += list[i].b;
  }
  const n: number = Math.max(1, list.length);
  return {
    r: Math.round(sr / n),
    g: Math.round(sg / n),
    b: Math.round(sb / n)
  };
}

function colorDistance(r1: number, g1: number, b1: number, r2: number, g2: number, b2: number): number {
  const dr: number = r1 - r2;
  const dg: number = g1 - g2;
  const db: number = b1 - b2;
  return Math.sqrt(0.30 * dr * dr + 0.59 * dg * dg + 0.11 * db * db);
}

function minColorDistance(r: number, g: number, b: number, palette: ColorSample[]): number {
  let best: number = 9999;
  for (let i = 0; i < palette.length; i++) {
    const d: number = colorDistance(r, g, b, palette[i].r, palette[i].g, palette[i].b);
    if (d < best) {
      best = d;
    }
  }
  return best;
}

function runBorderFloodFill(
  rgba: Uint8Array,
  w: number,
  h: number,
  palette: ColorSample[],
  tolerance: number
): Uint8Array {
  const total: number = w * h;
  const mask = new Uint8Array(total);
  const visited = new Uint8Array(total);
  const queue = new Int32Array(total);
  let head: number = 0;
  let tail: number = 0;

  const trySeed = (idx: number): void => {
    if (visited[idx] === 1) {
      return;
    }
    const pIdx: number = idx * 4;
    if (rgba[pIdx + 3] < 24 || minColorDistance(rgba[pIdx], rgba[pIdx + 1], rgba[pIdx + 2], palette) <= tolerance) {
      visited[idx] = 1;
      mask[idx] = 1;
      queue[tail] = idx;
      tail += 1;
    }
  };

  for (let x = 0; x < w; x++) {
    trySeed(x);
    trySeed((h - 1) * w + x);
  }
  for (let y = 1; y < h - 1; y++) {
    trySeed(y * w);
    trySeed(y * w + (w - 1));
  }

  while (head < tail) {
    const cur: number = queue[head];
    head += 1;
    const cx: number = cur % w;
    const cy: number = (cur - cx) / w;

    if (cx > 0) {
      trySeed(cur - 1);
    }
    if (cx + 1 < w) {
      trySeed(cur + 1);
    }
    if (cy > 0) {
      trySeed(cur - w);
    }
    if (cy + 1 < h) {
      trySeed(cur + w);
    }
  }

  return mask;
}

function countMaskOnes(mask: Uint8Array): number {
  let count: number = 0;
  for (let i = 0; i < mask.length; i++) {
    if (mask[i] === 1) {
      count += 1;
    }
  }
  return count;
}

/**
 * 计算前景不透明像素的紧凑外接矩形，并按 padRatio 留白，确保抠出衣物与头像居中饱满
 */
export function computeOpaqueBoundingBox(
  rgba: Uint8Array,
  width: number,
  height: number,
  alphaThreshold: number,
  padRatio: number
): PixelRect {
  const w: number = Math.max(1, Math.round(width));
  const h: number = Math.max(1, Math.round(height));
  if (rgba.length < w * h * 4) {
    return { x: 0, y: 0, width: w, height: h };
  }

  let minX: number = w;
  let minY: number = h;
  let maxX: number = -1;
  let maxY: number = -1;

  for (let y = 0; y < h; y++) {
    const rowBase: number = y * w;
    for (let x = 0; x < w; x++) {
      const a: number = rgba[(rowBase + x) * 4 + 3];
      if (a >= alphaThreshold) {
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
      }
    }
  }

  if (maxX < minX || maxY < minY) {
    return { x: 0, y: 0, width: w, height: h };
  }

  const boxW: number = maxX - minX + 1;
  const boxH: number = maxY - minY + 1;
  const padX: number = Math.round(boxW * padRatio);
  const padY: number = Math.round(boxH * padRatio);

  return clampRectToBounds(
    minX - padX,
    minY - padY,
    boxW + padX * 2,
    boxH + padY * 2,
    w,
    h
  );
}
