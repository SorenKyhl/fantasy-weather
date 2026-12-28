"""Read paired device reports and traces from the capture tools or git."""
import gzip


def plain_name(path):
    return path.with_suffix('') if path.suffix == '.gz' else path


def companion(path):
    name = plain_name(path)
    if name.name == 'frames.csv':
        return name.with_name('metrics.json')
    if name.name == 'metrics.json':
        return name.with_name('frames.csv')
    return name.with_suffix('.json' if name.suffix == '.csv' else '.csv')


def open_text(path):
    if path.suffix == '.gz':
        return gzip.open(path, 'rt', encoding='utf-8')
    if path.exists():
        return path.open(encoding='utf-8')
    return gzip.open(str(path) + '.gz', 'rt', encoding='utf-8')
