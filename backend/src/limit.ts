// A cap on how often one account may do something that costs us a write or a log line.
// It lives in the memory of one instance: enough to stop a loop, with no Firestore read
// for each request. With several instances the cap is that many times higher.
export function limiter(max: number, windowMs: number, now: () => Date): (key: string) => boolean {
  const hits = new Map<string, number[]>()
  return key => {
    const at = now().getTime()
    // Accounts that stopped long ago must not stay in memory for ever.
    if (hits.size > 10_000) for (const [k, times] of hits) if (at - times.at(-1)! >= windowMs) hits.delete(k)
    const recent = (hits.get(key) ?? []).filter(t => at - t < windowMs)
    if (recent.length >= max) return false
    hits.set(key, [...recent, at])
    return true
  }
}
