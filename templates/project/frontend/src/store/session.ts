let localReset = () => {}

export function registerLocalReset(reset: () => void) {
  localReset = reset
}

export function clearLocalAuth() {
  localReset()
}

/** 把一段异步操作放进某个互斥区执行。 */
export type SessionLock = <Result>(operation: () => Promise<Result>) => Promise<Result>

/**
 * 同源所有标签页共用的互斥锁（Web Locks API）。
 *
 * 会话令牌在 Cookie 里，所有标签页共用一份；刷新会轮换令牌、旧令牌立即作废。
 * 只在单个标签页内串行的话，两个标签页同时拿同一个旧令牌去刷新，只有一个成功，
 * 另一个 401 被踢下线。放进同一把跨标签页的锁后，后进去的那个发请求时浏览器带的
 * 已经是前一个刷新写回的新 Cookie，照样成功。
 * 浏览器不支持 Web Locks（很老的版本 / 非安全上下文）时退化为直接执行。
 */
export function crossTabLock(name: string): SessionLock {
  return <Result>(operation: () => Promise<Result>): Promise<Result> => {
    const locks = typeof navigator === 'undefined' ? undefined : navigator.locks
    if (!locks) return operation()
    return locks.request(name, operation) as Promise<Result>
  }
}

const noLock: SessionLock = (operation) => operation()

export function createSessionActions<Token>(actions: {
  revoke: () => Promise<unknown>
  rotate: () => Promise<Token>
  clear: () => void
  save: (token: Token) => void
  active: () => boolean
  /** 跨标签页互斥；不传则只在本标签页内串行 */
  lock?: SessionLock
}) {
  const lock = actions.lock ?? noLock
  let pending: Promise<unknown> = Promise.resolve()
  function serialize<Result>(operation: () => Promise<Result>): Promise<Result> {
    const result = pending.then(() => lock(operation))
    pending = result.catch(() => {})
    return result
  }
  return {
    logout: () => serialize(async () => {
      await actions.revoke()
      actions.clear()
    }),
    refresh: () => serialize(async () => {
      if (!actions.active()) throw new Error('当前没有可刷新的会话')
      const token = await actions.rotate()
      actions.save(token)
    }),
  }
}
