/*
 * ShareKit 兼容层 —— 开鸿 OS x86 (OpenHarmony API23) 无 @kit.ShareKit。
 * 这里提供 systemShare / harmonyShare 的同名类型与最小实现：
 * - SharedData：仅作数据载体（保留原构造参数形状）
 * - ShareController.show()：直接 reject，令调用方走已有的剪贴板兜底路径
 * - harmonyShare：手势分享在系统分享缺失时不可用，on/off 空实现
 *
 * 本文件为 GPLv3 衍生作品的一部分（遵循上游许可证）。
 */

import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';

export interface SharedDataOptions {
  utd?: string;
  content?: string;
  title?: string;
  description?: string;
  thumbnailUri?: string;
}

export namespace systemShare {
  export class SharedData {
    utd: string;
    content: string;
    title: string;
    description: string;
    thumbnailUri: string;

    constructor(options: SharedDataOptions) {
      this.utd = options.utd ?? '';
      this.content = options.content ?? '';
      this.title = options.title ?? '';
      this.description = options.description ?? '';
      this.thumbnailUri = options.thumbnailUri ?? '';
    }
  }

  export enum SharePreviewMode { DETAIL = 0, LIST = 1 }
  export enum SelectionMode { SINGLE = 0, MULTIPLE = 1 }

  export interface ShareOptions {
    previewMode?: SharePreviewMode;
    selectionMode?: SelectionMode;
  }

  export class ShareController {
    private data: SharedData;

    constructor(data: SharedData) {
      this.data = data;
    }

    async show(context: common.UIAbilityContext, options?: ShareOptions): Promise<void> {
      // 系统分享面板不可用 → reject 让调用方走剪贴板兜底
      throw new Error('ShareKit not available on OpenHarmony x86');
    }
  }
}

export namespace harmonyShare {
  export interface SharableTarget {
    share(data: systemShare.SharedData): Promise<void>;
  }

  export function on(event: string, callback: (target: SharableTarget) => void): void {
    // no-op
  }

  export function off(event: string, callback: (target: SharableTarget) => void): void {
    // no-op
  }
}
