// 前端全局错误捕获上报 SDK
// 挂载 window.onerror + unhandledrejection，捕获未处理的 JS 错误与 Promise rejection，
// 上报到后端 /report-front-error（公共路由，无需登录）。
// 用独立 axios 实例（不走业务 instance，避免错误弹窗循环 + 不受 JWT 拦截干扰）。
import axios from 'axios'
import { ApiError, baseURL } from '../api/http'

// 独立 axios 实例：仅用于错误上报，超时短、不重试、静默失败
const reportInstance = axios.create({
  baseURL,
  timeout: 5000,
  withCredentials: true,
})

interface FrontErrorReport {
  message: string
  source: string
  stack: string
  url: string
  kind: string
}

/** 上报错误（静默，失败不影响前端） */
function report(payload: FrontErrorReport) {
  reportInstance
    .post('/report-front-error', payload)
    .catch(() => {
      // 上报失败静默忽略，避免错误上报本身再引发错误循环
    })
}

/** 截断过长字符串 */
function truncate(s: string, max: number): string {
  if (!s) return ''
  return s.length > max ? s.slice(0, max) : s
}

/**
 * 这个 rejection 是不是「接口失败」。
 *
 * 接口失败不上报：服务端自己已经知道（它就是响应的那一方，日志里也有），
 * 用户也已经看到提示，再往 front_error_log 里写一条纯属噪音 —— 后台限流上线后
 * 快速切菜单撞上 429，一轮能灌几十条 "Request failed with status code 429"，
 * 把真正的前端 JS 异常挤出视野。
 *
 * 两类：
 *  - axios 错误：网络层/框架层真实非 2xx（429、超时、断网）；
 *  - ApiError：api/http.ts 的 request() 因 body.code 非 2xx 抛出的业务错误。
 *
 * 其它一切（真实 JS 运行时错误、非接口的 Promise rejection）照旧上报。
 */
function isApiFailure(reason: unknown): boolean {
  return axios.isAxiosError(reason) || reason instanceof ApiError
}

/**
 * 浏览器自身的无害告警，不是业务代码的异常。
 *
 * ResizeObserver 在一帧内没能把尺寸变化通知完时会抛这条（Element Plus 的表格、
 * 弹窗在布局抖动时就会触发）。它不影响功能，规范里也只是一条提示，但每次窗口缩放
 * 都会打一条，几分钟就能把前端错误日志表灌满，把真正的 JS 异常淹没。
 * Chrome 的旧文案是 "loop limit exceeded"，新文案是 "loop completed with undelivered notifications"。
 */
const BENIGN_BROWSER_NOISE = [/^ResizeObserver loop (limit exceeded|completed with undelivered notifications)/]

export function isBenignBrowserNoise(message: string | undefined | null): boolean {
  if (!message) return false
  // Firefox / 某些 Chrome 版本会带 "Uncaught " 或 "Error: " 前缀
  const normalized = message.replace(/^(Uncaught\s+)?(Error:\s*)?/, '')
  return BENIGN_BROWSER_NOISE.some((pattern) => pattern.test(normalized))
}

/** 安装全局错误捕获 */
export function setupFrontErrorReporting() {
  // 1. 同步运行时错误
  window.addEventListener('error', (event) => {
    const target = event.target
    // 忽略资源加载错误（img/script/link 等），只关注 JS 错误
    if (target && (target as HTMLElement).tagName && !(event instanceof ErrorEvent)) {
      return
    }
    const e = event as ErrorEvent
    if (isBenignBrowserNoise(e.message)) return
    report({
      message: truncate(e.message || 'Unknown error', 1000),
      source: truncate(e.filename ? `${e.filename}:${e.lineno}:${e.colno}` : '', 500),
      stack: truncate(e.error?.stack ?? '', 8000),
      url: window.location.href,
      kind: 'error',
    })
  })

  // 2. 未处理的 Promise rejection
  window.addEventListener('unhandledrejection', (event) => {
    const reason = event.reason
    // 接口失败不算前端异常，直接跳过（见 isApiFailure）
    if (isApiFailure(reason)) return
    let message = 'Unhandled promise rejection'
    let stack = ''
    if (reason instanceof Error) {
      message = reason.message || message
      stack = reason.stack || ''
    } else if (typeof reason === 'string') {
      message = reason
    } else {
      try {
        message = JSON.stringify(reason)
      } catch {
        message = 'Unhandled promise rejection'
      }
    }
    report({
      message: truncate(message, 1000),
      source: '',
      stack: truncate(stack, 8000),
      url: window.location.href,
      kind: 'unhandledrejection',
    })
  })
}
