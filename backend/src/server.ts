import {buildApp} from './app.ts'
import {newErrorRef} from './ids.ts'
import {createLogger, stdoutWriter} from './log.ts'
import {createDeps} from './runtime.ts'

// The process never stops without saying why: one JSON line with a ref, then exit.
const log = createLogger(stdoutWriter)
const stop = (name: string) => (error: unknown) => {
  log.error(name, {error_ref: newErrorRef(), error})
  process.exit(1)
}
process.on('uncaughtException', stop('api.process.crashed'))
process.on('unhandledRejection', stop('api.process.crashed'))

try {
  const deps = createDeps()
  const app = buildApp(deps)
  // Cloud Run sends SIGTERM before it stops an instance: finish the requests in flight.
  process.on('SIGTERM', () => void app.close())
  await app.listen({host: '0.0.0.0', port: deps.config.port})
  deps.log.info('api.server.started', {port: deps.config.port, runtime_env: deps.config.runtimeEnv, project_id: deps.config.projectId, ingest_source: deps.config.ingestSource})
} catch (error) {
  // A bad setting or a taken port.
  stop('api.server.failed')(error)
}
