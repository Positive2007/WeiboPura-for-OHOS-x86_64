/*
 * rcp 兼容层 —— 用 @ohos.net.http 实现 RemoteCommunicationKit 的最小子集。
 * 移植说明：开鸿 OS x86 (OpenHarmony API23) 无 @kit.RemoteCommunicationKit，
 * 但原工程 HttpClient / WeiboHttpClient / WeiboService 依赖 rcp.Session/Request/
 * Response/Form。这里提供同签名实现，业务代码只需把 import 路径改到本文件。
 *
 * 本文件为 GPLv3 衍生作品的一部分（遵循上游 WeiboPura/TiebaPura 许可证）。
 */

import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';

export interface TransferConfig {
  autoRedirect?: boolean;
  maxAutoRedirects?: number;
  timeout?: TimeoutConfig;
}

export interface TimeoutConfig {
  connectMs?: number;
  transferMs?: number;
}

export interface RequestConfig {
  transfer?: TransferConfig;
}

export interface SessionConfig {
  requestConfiguration?: RequestConfig;
}

export interface SharedDataInit {
  utd?: string;
  content?: string;
  title?: string;
  description?: string;
  thumbnailUri?: string;
}

/** rcp.Form 构造参数（微博点赞/评论表单字段）。 */
export interface FormInit {
  id?: string;
  content?: string;
}

export namespace rcp {
  /** 兼容 rcp.Form：键值对表单，序列化为 application/x-www-form-urlencoded。 */
  export class Form {
    keys: string[] = [];
    private fields: Map<string, string> = new Map<string, string>();

    constructor(init?: FormInit) {
      if (init) {
        Object.keys(init).forEach((key: string): void => {
          this.fields.set(key, (init as Record<string, string>)[key]);
          this.keys.push(key);
        });
      }
    }

    set(name: string, value: string): void {
      if (!this.fields.has(name)) {
        this.keys.push(name);
      }
      this.fields.set(name, value);
    }

    serialize(): string {
      const parts: string[] = [];
      this.fields.forEach((value: string, key: string): void => {
        parts.push(`${encodeURIComponent(key)}=${encodeURIComponent(value)}`);
      });
      return parts.join('&');
    }
  }

  /** 兼容 rcp.Response。 */
  export class Response {
    statusCode: number;
    headers: Record<string, Object>;
    body: ArrayBuffer | undefined;
    private text: string;

    constructor(code: number, head: Record<string, Object>, data: ArrayBuffer, raw: string) {
      this.statusCode = code;
      this.headers = head;
      this.body = data;
      this.text = raw;
    }

    async toString(): Promise<string> {
      return this.text;
    }
  }

  /** 兼容 rcp.Request。 */
  export class Request {
    url: string;
    method: string;
    headers: Record<string, string> = {};
    content: Object | undefined = undefined;
    connectOnly: boolean = false;

    constructor(u: string, m: string) {
      this.url = u;
      this.method = m;
    }
  }

  /** 兼容 rcp.Session：fetch 用 http.createHttp 实现。 */
  export class Session {
    private config: SessionConfig;

    constructor(config?: SessionConfig) {
      this.config = config ?? {};
    }

    /** 兼容 rcp.Session.close()：http 无长连接会话，close 为空操作。 */
    async close(): Promise<void> {
      // no-op
    }

    private timeoutMs(): number {
      const transfer: TransferConfig | undefined = this.config.requestConfiguration?.transfer;
      if (transfer === undefined || transfer.timeout === undefined) {
        return 20000;
      }
      const t: TimeoutConfig = transfer.timeout;
      const readMs: number = t.transferMs ?? 12000;
      // readTimeout should be the transfer budget alone, not connect+transfer.
      // Adding them made a stalled request spin for ~45s in the UI.
      return Math.max(readMs, 12000);
    }

    private connectTimeoutMs(): number {
      const transfer: TransferConfig | undefined = this.config.requestConfiguration?.transfer;
      const t: TimeoutConfig | undefined = transfer?.timeout;
      return Math.min(t?.connectMs ?? 8000, 8000);
    }

    async fetch(req: Request): Promise<Response> {
      const header: Record<string, string> = {};
      Object.keys(req.headers).forEach((k: string): void => {
        header[k] = req.headers[k];
      });

      let body: string | ArrayBuffer | undefined = undefined;
      if (req.content instanceof Form) {
        header['Content-Type'] = 'application/x-www-form-urlencoded; charset=UTF-8';
        body = (req.content as Form).serialize();
      } else if (req.content instanceof ArrayBuffer) {
        body = req.content as ArrayBuffer;
      } else if (typeof req.content === 'string') {
        body = req.content as string;
      }

      if (req.connectOnly) {
        // 兼容 connectOnly：http 模块没有对应能力，降级为普通 GET 但丢弃响应。
        const warm = http.createHttp();
        try {
          await warm.request(req.url, {
            method: http.RequestMethod.GET,
            header: header,
            connectTimeout: 15000,
            readTimeout: 30000
          });
        } catch (e) {
          // best-effort connection warming
        } finally {
          warm.destroy();
        }
        return new Response(200, {}, new ArrayBuffer(0), '');
      }

      const httpRequest = http.createHttp();
      try {
        const options: http.HttpRequestOptions = {
          method: req.method === 'POST' ? http.RequestMethod.POST : http.RequestMethod.GET,
          header: header,
          expectDataType: http.HttpDataType.ARRAY_BUFFER,
          connectTimeout: this.connectTimeoutMs(),
          readTimeout: this.timeoutMs(),
          usingCache: false,
          priority: 1
        };
        const result = await httpRequest.request(req.url, options);
        const respHeaders: Record<string, Object> = {};
        if (result.header) {
          Object.keys(result.header).forEach((k: string): void => {
            respHeaders[k] = result.header[k] as Object;
          });
        }
        const data: ArrayBuffer = result.result instanceof ArrayBuffer
          ? result.result as ArrayBuffer
          : new ArrayBuffer(0);
        let text = '';
        try {
          text = new util.TextDecoder().decodeToString(new Uint8Array(data));
        } catch (e) {
          text = '';
        }
        return new Response(result.responseCode, respHeaders, data, text);
      } catch (error) {
        const be: BusinessError = error as BusinessError;
        throw new Error(`HTTP request failed: ${be.message ?? 'unknown'}`);
      } finally {
        httpRequest.destroy();
      }
    }
  }

  export function createSession(config?: SessionConfig): Session {
    return new Session(config);
  }
}
