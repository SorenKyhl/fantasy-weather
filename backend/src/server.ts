import {buildApp} from './app.ts'
import {newErrorRef} from './ids.ts'
import {createLogger, stdoutWriter} from './log.ts'
import {createDeps} from './runtime.ts'

try {
  const deps = createDeps()
  const app = buildApp(deps)
  // Cloud Run sends SIGTERM before it stops an instance: finish the requests in flight.
  process.on('SIGTERM', () => void app.close())
  await app.listen({host: '0.0.0.0', port: deps.config.port})
  deps.log.info('api.server.started', {port: deps.config.port, runtime_env: deps.config.runtimeEnv, project_id: deps.config.projectId, ingest_source: deps.config.ingestSource})
} catch (error) {
  // A bad setting or a taken port: one JSON line like every other failure, then stop.
  createLogger(stdoutWriter).error('api.server.failed', {error_ref: newErrorRef(), error})
  process.exit(1)
}
