/*
 * uiMaterial 兼容层 —— 开鸿 OS x86 (OpenHarmony API23) 无 @kit.ArkUI/uiMaterial。
 * 官方 uiMaterial 命名空间为 API 26 独有的沉浸光感材质能力，API 23 SDK 中不存在。
 * 这里提供同签名的空壳实现：
 * - Material / ImmersiveMaterial：仅作类型占位与构造兼容，不产生任何视觉效果
 * - ImmersiveStyle：保留枚举值，保证调用点零改动
 * 业务代码中的 `.systemMaterial()` 链式调用已在移植时删除（API23 组件无此方法）。
 *
 * 本文件为 GPLv3 衍生作品的一部分（遵循上游 WeiboPura/TiebaPura 许可证）。
 */

export namespace uiMaterial {
  export enum ImmersiveStyle {
    ULTRA_THIN,
    THIN,
    REGULAR,
    THICK
  }

  export interface ImmersiveLightEffectOptions {
    color?: string | null;
  }

  export interface ImmersiveMaterialOptions {
    style?: ImmersiveStyle;
    interactive?: boolean;
    lightEffect?: ImmersiveLightEffectOptions | null;
    applyShadow?: boolean;
    materialColor?: string;
    colorInvert?: boolean;
  }

  export class Material {
    private readonly compatMarker: boolean = true;
  }

  export class ImmersiveMaterial extends Material {
    constructor(options?: ImmersiveMaterialOptions) {
      super();
      // API23 无沉浸光感能力，构造为空操作。
    }
  }
}
