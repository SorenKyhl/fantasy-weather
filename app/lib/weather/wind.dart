import 'dart:math' as math;
import 'dart:typed_data';

/// NOAA's GFS 1° product. Request the last three-hour valid time from a
/// completed run. The six-hour lead leaves time for the model to be published.
abstract final class WindGrid {
  static const _count = 360 * 181;

  static DateTime validAt(DateTime instant) {
    final t = instant.toUtc();
    return DateTime.utc(t.year, t.month, t.day, t.hour ~/ 3 * 3);
  }

  static DateTime _cycle(DateTime valid) =>
      DateTime.utc(valid.year, valid.month, valid.day, valid.hour ~/ 6 * 6 - 6);

  static Map<String, String> query(DateTime valid) {
    final cycle = _cycle(valid);
    final date = cycle.toIso8601String().substring(0, 10).replaceAll('-', '');
    final hour = cycle.hour.toString().padLeft(2, '0');
    final lead = valid.difference(cycle).inHours.toString().padLeft(3, '0');
    return {
      'dir': '/gfs.$date/$hour/atmos',
      'file': 'gfs.t${hour}z.pgrb2.1p00.f$lead',
      'var_UGRD': 'on',
      'var_VGRD': 'on',
      'lev_10_m_above_ground': 'on',
    };
  }

  /// Deliberately limited to two complete, north-first, earth-relative 10 m
  /// fields. Reject other grid/packing templates and keep the previous texture.
  /// Output pairs are signed 16-bit U/V in 1/256 m/s, suitable for Metal.
  static Uint8List decode(Uint8List bytes, DateTime valid) {
    final data = ByteData.sublistView(bytes);
    final out = Int16List(2 * _count);
    final fields = <int>{};
    var position = 0;
    final run = _cycle(valid);

    for (var field = 0; field < 2; field++) {
      _require(
        position + 16 <= bytes.length &&
            data.getUint32(position) == 0x47524942 &&
            data.getUint16(position + 6) == 2,
      );
      final size = data.getUint64(position + 8);
      _require(size > 20 && size <= bytes.length - position);
      final end = position + size - 4;
      _require(data.getUint32(end) == 0x37373737);
      position += 16;
      ByteData section(int number, int minSize) {
        _require(position + 5 <= end);
        final length = data.getUint32(position);
        _require(
          length >= minSize &&
              position + length <= end &&
              data.getUint8(position + 4) == number,
        );
        final result = ByteData.sublistView(bytes, position, position + length);
        position += length;
        return result;
      }

      final id = section(1, 21);
      _require(
        id.getUint16(5) == 7 &&
            id.getUint16(12) == run.year &&
            id.getUint8(14) == run.month &&
            id.getUint8(15) == run.day &&
            id.getUint8(16) == run.hour &&
            id.getUint16(17) == 0,
      );
      final grid = section(3, 72);
      _require(
        grid.getUint32(6) == _count &&
            grid.getUint16(12) == 0 &&
            grid.getUint32(30) == 360 &&
            grid.getUint32(34) == 181 &&
            grid.getUint32(46) == 90000000 &&
            grid.getUint32(50) == 0 &&
            grid.getUint8(54) & 8 == 0 &&
            grid.getUint32(55) == (0x80000000 | 90000000) &&
            grid.getUint32(59) == 359000000 &&
            grid.getUint32(63) == 1000000 &&
            grid.getUint32(67) == 1000000 &&
            grid.getUint8(71) == 0,
      );
      final product = section(4, 34);
      final channel = product.getUint8(10) - 2;
      _require(
        product.getUint16(7) == 0 &&
            product.getUint8(9) == 2 &&
            (channel == 0 || channel == 1) &&
            fields.add(channel) &&
            product.getUint8(17) == 1 &&
            product.getUint32(18) == valid.difference(run).inHours &&
            product.getUint8(22) == 103 &&
            product.getUint8(23) == 0 &&
            product.getUint32(24) == 10,
      );
      final representation = section(5, 49);
      _require(section(6, 6).getUint8(5) == 255);
      final packed = section(7, 5);
      _require(position == end);
      _unpack(representation, _Bits(packed, 5), channel, out);
      position += 4;
    }
    _require(position == bytes.length);
    return Uint8List.view(out.buffer);
  }

  // GRIB2 templates 5.3 and 7.3, complex packing with second differences.
  static void _unpack(ByteData spec, _Bits bits, int channel, Int16List out) {
    final groups = spec.getUint32(31);
    final size = 8 * spec.getUint8(48);
    _require(
      spec.getUint32(5) == _count &&
          spec.getUint16(9) == 3 &&
          spec.getUint8(21) == 1 &&
          spec.getUint8(22) == 0 &&
          spec.getUint8(47) == 2 &&
          size > 0 &&
          size <= 24 &&
          groups > 0 &&
          groups <= _count,
    );
    final reference = spec.getFloat32(11);
    final binary = _signed(spec.getUint16(15), 16);
    final decimal = _signed(spec.getUint16(17), 16);
    _require(reference.isFinite && binary.abs() <= 20 && decimal.abs() <= 10);
    final scale = math.pow(2.0, binary).toDouble();
    final multiplier = math.pow(10.0, -decimal).toDouble();
    final first = bits.read(size), second = bits.read(size);
    final minimum = _signed(bits.read(size), size);
    final ref = bits.column(groups, spec.getUint8(19));
    final widths = bits.column(groups, spec.getUint8(36));
    final lengths = bits.column(groups, spec.getUint8(46));
    var i = 0, a = 0, b = 0;
    for (var g = 0; g < groups; g++) {
      final width = widths[g] + spec.getUint8(35);
      final length = g == groups - 1
          ? spec.getUint32(42)
          : spec.getUint32(37) + lengths[g] * spec.getUint8(41);
      _require(i + length <= _count && width <= 24);
      for (final stop = i + length; i < stop; i++) {
        final delta = minimum + ref[g] + bits.read(width);
        final value = i == 0
            ? first
            : i == 1
            ? second
            : delta + 2 * b - a;
        final speed = (reference + value * scale) * multiplier;
        _require(speed.abs() < 128);
        out[2 * i + channel] = (speed * 256).round();
        a = b;
        b = value;
      }
    }
    _require(i == _count && bits.exhausted);
  }
}

int _signed(int value, int bits) {
  final sign = 1 << (bits - 1);
  return value & sign == 0 ? value : sign - value;
}

void _require(bool valid) {
  if (!valid) {
    throw const FormatException('Unsupported or incomplete GFS wind grid');
  }
}

class _Bits {
  _Bits(this._data, this._offset);
  final ByteData _data;
  int _offset, _buffer = 0, _remaining = 0;
  bool get exhausted => _offset == _data.lengthInBytes;

  int read(int width) {
    while (_remaining < width) {
      _require(!exhausted);
      _buffer = (_buffer << 8) | _data.getUint8(_offset++);
      _remaining += 8;
    }
    _remaining -= width;
    return (_buffer >> _remaining) & ((1 << width) - 1);
  }

  List<int> column(int count, int width) {
    _require(width <= 24);
    final result = List.generate(count, (_) => read(width), growable: false);
    _remaining = 0; // Each descriptor list ends on an octet boundary.
    return result;
  }
}
