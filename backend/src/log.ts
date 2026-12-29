// One JSON line per thing that happened, in the shape Cloud Logging parses from stdout:
// severity, message (a dotted name), timestamp, flat fields, and labels for the ids a
// person searches by. docs/events.md lists every name.

export type LogFields = Record<string, unknown>
type Severity = 'INFO' | 'WARNING' | 'ERROR'

export interface Logger {
  info(name: string, fields?: LogFields): void
  warn(name: string, fields?: LogFields): void
  error(name: string, fields?: LogFields): void
  // A logger that adds these fields to every line.
  child(fields: LogFields): Logger
}

const LABEL_KEYS = ['user_id', 'league_id', 'week', 'request_id', 'error_ref']

export function createLogger(write: (line: string) => void, base: LogFields = {}): Logger {
  function emit(severity: Severity, name: string, fields: LogFields = {}) {
    const labels: Record<string, string> = {service_name: 'fs-api', source: 'server'}
    const flat: LogFields = {}
    for (const [key, value] of Object.entries({...base, ...fields})) {
      if (value === undefined || value === null) continue
      if (LABEL_KEYS.includes(key)) labels[key] = String(value)
      else if (value instanceof Error) Object.assign(flat, {error_message: value.message, error_stack: value.stack})
      else flat[key] = value
    }
    // The fixed keys come last, so a field of the same name cannot replace them.
    write(JSON.stringify({...flat, severity, message: name, timestamp: new Date().toISOString(), 'logging.googleapis.com/labels': labels}))
  }
  return {
    info: (name, fields) => emit('INFO', name, fields),
    warn: (name, fields) => emit('WARNING', name, fields),
    error: (name, fields) => emit('ERROR', name, fields),
    child: fields => createLogger(write, {...base, ...fields}),
  }
}

export const stdoutWriter = (line: string) => void process.stdout.write(line + '\n')
