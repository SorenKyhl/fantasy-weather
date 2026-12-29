import {buildApp} from './app.ts'
import {createDeps} from './runtime.ts'

const deps = createDeps()
const app = buildApp(deps)
// Cloud Run sends SIGTERM before it stops an instance: finish the requests in flight.
process.on('SIGTERM', () => void app.close())
await app.listen({host: '0.0.0.0', port: deps.config.port})
deps.log.info('api.server.started', {port: deps.config.port, runtime_env: deps.config.runtimeEnv, project_id: deps.config.projectId, ingest_source: deps.config.ingestSource})
