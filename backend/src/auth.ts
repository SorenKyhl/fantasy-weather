import {OAuth2Client} from 'google-auth-library'
import type {Config} from './config.ts'
import {AppError} from './errors.ts'
import type {Logger} from './log.ts'

const bearer = (authorization: string | undefined) => /^Bearer (.+)$/.exec(authorization ?? '')?.[1]
export {bearer as bearerToken}

// People sign in with Google. Email and password is for debugging and agents, where the
// config allows it. An anonymous account can look at the sample league and nothing else.
export function assertMayPlay(provider: string, allowPasswordSignIn: boolean): void {
  if (provider === 'google.com' || (provider === 'password' && allowPasswordSignIn)) return
  throw new AppError(403, 'auth/google_required', 'Sign in with Google to create or join a league.', {sign_in_provider: provider})
}

// Cloud Scheduler calls the scheduler routes with an OIDC token for its service account.
// On the emulator there is no Google to ask, so the check is bypassed, and each bypass is logged.
export function schedulerVerifier(config: Config, log: Logger, client: Pick<OAuth2Client, 'verifyIdToken'> = new OAuth2Client()): (authorization: string | undefined, request_id: string) => Promise<void> {
  if (!config.scheduler) {
    return async (_authorization, request_id) => log.warn('auth.oidc.bypassed', {request_id, reason: 'RUNTIME_ENV=emulator', project_id: config.projectId})
  }
  const {audience, serviceAccount} = config.scheduler
  return async authorization => {
    const token = bearer(authorization)
    if (!token) throw new AppError(401, 'auth/missing_token', 'Not signed in.')
    let email: string | undefined, verified: boolean | undefined
    try {
      const payload = (await client.verifyIdToken({idToken: token, audience})).getPayload()
      email = payload?.email
      verified = payload?.email_verified
    } catch (error) {
      throw new AppError(401, 'auth/invalid_scheduler_token', 'Not allowed.', {}, {cause: error})
    }
    if (email !== serviceAccount || !verified) throw new AppError(403, 'auth/not_scheduler', 'Not allowed.', {token_email: email ?? null})
  }
}
