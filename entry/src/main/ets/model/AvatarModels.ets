/**
 * 虚拟试衣模特身形轮廓风格
 */
export enum BodyStyle {
  SLIM = 'slim',
  STANDARD = 'standard',
  TALL = 'tall'
}

/**
 * 试衣镜背景氛围
 */
export enum StageBackdrop {
  WARM_STUDIO = 'warm_studio',
  MINIMAL_DAYLIGHT = 'minimal_daylight',
  SOFT_SAGE = 'soft_sage'
}

export interface BodyStyleMeta {
  style: BodyStyle;
  label: string;
  shoulderWidth: number;
  torsoHeight: number;
}

export interface StageBackdropMeta {
  backdrop: StageBackdrop;
  label: string;
  bgStart: string;
  bgEnd: string;
  accentColor: string;
}

export const BODY_STYLE_LIST: BodyStyleMeta[] = [
  { style: BodyStyle.SLIM, label: '轻盈修身', shoulderWidth: 112, torsoHeight: 112 },
  { style: BodyStyle.STANDARD, label: '自然标准', shoulderWidth: 124, torsoHeight: 118 },
  { style: BodyStyle.TALL, label: '高挑修长', shoulderWidth: 120, torsoHeight: 128 }
];

export const STAGE_BACKDROP_LIST: StageBackdropMeta[] = [
  {
    backdrop: StageBackdrop.WARM_STUDIO,
    label: '暖米试衣镜',
    bgStart: '#FBF7F0',
    bgEnd: '#F0E6D8',
    accentColor: '#C86D51'
  },
  {
    backdrop: StageBackdrop.MINIMAL_DAYLIGHT,
    label: '日光白棚',
    bgStart: '#FCFCFB',
    bgEnd: '#EEEEEB',
    accentColor: '#3D3A35'
  },
  {
    backdrop: StageBackdrop.SOFT_SAGE,
    label: '清浅鼠尾草',
    bgStart: '#F4F8F6',
    bgEnd: '#E2ECE7',
    accentColor: '#2B7A67'
  }
];

export function getBodyStyleMeta(style: BodyStyle): BodyStyleMeta {
  for (let i = 0; i < BODY_STYLE_LIST.length; i++) {
    if (BODY_STYLE_LIST[i].style === style) {
      return BODY_STYLE_LIST[i];
    }
  }
  return BODY_STYLE_LIST[1];
}

export function getStageBackdropMeta(backdrop: StageBackdrop): StageBackdropMeta {
  for (let i = 0; i < STAGE_BACKDROP_LIST.length; i++) {
    if (STAGE_BACKDROP_LIST[i].backdrop === backdrop) {
      return STAGE_BACKDROP_LIST[i];
    }
  }
  return STAGE_BACKDROP_LIST[0];
}

/**
 * 用户真人头像与虚拟试衣模特配置（全量离线存储在本地沙箱与 Preferences）
 */
export class UserAvatarProfile {
  /** 抠出的人脸透明 PNG 相对路径（avatar/face_xxx.png） */
  faceCutoutPath: string = '';
  /** 原始上传人像备份路径（用于重新抠脸或调参） */
  rawPortraitPath: string = '';
  /** 试衣台上头像缩放比例（0.80 ~ 1.30） */
  faceScale: number = 1.0;
  /** 试衣台上头像垂直微调（-16 ~ +16 vp） */
  faceOffsetY: number = 0;
  /** 抠脸容差（本地兜底算法使用，18 ~ 65） */
  cutoutTolerance: number = 36;
  /** 抠图引擎来源标记：core_vision | smart_local | '' */
  cutoutEngine: string = '';
  /** 试衣模特身形比例 */
  bodyStyle: BodyStyle = BodyStyle.STANDARD;
  /** 试衣镜背景主题 */
  backdrop: StageBackdrop = StageBackdrop.WARM_STUDIO;
  updatedAt: number = 0;

  clone(): UserAvatarProfile {
    return cloneUserAvatarProfile(this);
  }
}

export function clampFaceScale(value: number): number {
  const clamped: number = Math.max(0.8, Math.min(1.3, value));
  return Math.round(clamped * 20) / 20.0;
}

export function clampFaceOffsetY(value: number): number {
  return Math.round(Math.max(-16, Math.min(16, value)));
}

export function cloneUserAvatarProfile(src: UserAvatarProfile): UserAvatarProfile {
  const copy = new UserAvatarProfile();
  copy.faceCutoutPath = src.faceCutoutPath;
  copy.rawPortraitPath = src.rawPortraitPath;
  copy.faceScale = clampFaceScale(src.faceScale);
  copy.faceOffsetY = clampFaceOffsetY(src.faceOffsetY);
  copy.cutoutTolerance = Math.round(Math.max(18, Math.min(65, src.cutoutTolerance)));
  copy.cutoutEngine = src.cutoutEngine;
  copy.bodyStyle = src.bodyStyle;
  copy.backdrop = src.backdrop;
  copy.updatedAt = src.updatedAt;
  return copy;
}

interface SerializedAvatarProfile {
  faceCutoutPath: string;
  rawPortraitPath: string;
  faceScale: number;
  faceOffsetY: number;
  cutoutTolerance: number;
  cutoutEngine: string;
  bodyStyle: string;
  backdrop: string;
  updatedAt: number;
}

function parseBodyStyleSafe(raw: string): BodyStyle {
  if (raw === BodyStyle.SLIM) {
    return BodyStyle.SLIM;
  }
  if (raw === BodyStyle.TALL) {
    return BodyStyle.TALL;
  }
  return BodyStyle.STANDARD;
}

function parseBackdropSafe(raw: string): StageBackdrop {
  if (raw === StageBackdrop.MINIMAL_DAYLIGHT) {
    return StageBackdrop.MINIMAL_DAYLIGHT;
  }
  if (raw === StageBackdrop.SOFT_SAGE) {
    return StageBackdrop.SOFT_SAGE;
  }
  return StageBackdrop.WARM_STUDIO;
}

export function serializeAvatarProfile(profile: UserAvatarProfile): string {
  const data: SerializedAvatarProfile = {
    faceCutoutPath: profile.faceCutoutPath,
    rawPortraitPath: profile.rawPortraitPath,
    faceScale: clampFaceScale(profile.faceScale),
    faceOffsetY: clampFaceOffsetY(profile.faceOffsetY),
    cutoutTolerance: profile.cutoutTolerance,
    cutoutEngine: profile.cutoutEngine,
    bodyStyle: profile.bodyStyle,
    backdrop: profile.backdrop,
    updatedAt: profile.updatedAt
  };
  return JSON.stringify(data);
}

export function deserializeAvatarProfile(jsonText: string): UserAvatarProfile {
  const profile = new UserAvatarProfile();
  if (jsonText.trim().length === 0) {
    return profile;
  }
  try {
    const raw: SerializedAvatarProfile = JSON.parse(jsonText) as SerializedAvatarProfile;
    profile.faceCutoutPath = raw.faceCutoutPath ?? '';
    profile.rawPortraitPath = raw.rawPortraitPath ?? '';
    profile.faceScale = clampFaceScale(raw.faceScale ?? 1.0);
    profile.faceOffsetY = clampFaceOffsetY(raw.faceOffsetY ?? 0);
    profile.cutoutTolerance = Math.round(Math.max(18, Math.min(65, raw.cutoutTolerance ?? 36)));
    profile.cutoutEngine = raw.cutoutEngine ?? '';
    profile.bodyStyle = parseBodyStyleSafe(raw.bodyStyle ?? '');
    profile.backdrop = parseBackdropSafe(raw.backdrop ?? '');
    profile.updatedAt = raw.updatedAt ?? 0;
  } catch (_err) {
    return new UserAvatarProfile();
  }
  return profile;
}
