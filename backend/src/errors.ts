// An error the API answers with on purpose. The client gets {code, userMessage, ref};
// the log line with the same ref has the rest.
export class AppError extends Error {
  readonly status: number
  readonly code: string
  readonly userMessage: string
  readonly details: Record<string, unknown>

  constructor(status: number, code: string, userMessage: string, details: Record<string, unknown> = {}, options?: ErrorOptions) {
    super(`${code}: ${userMessage}`, options)
    this.status = status
    this.code = code
    this.userMessage = userMessage
    this.details = details
  }
}

export interface ErrorBody {
  code: string
  userMessage: string
  ref: string
}
