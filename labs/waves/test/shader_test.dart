import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('shader compiles with the expected binding layout', () async {
    final program = await FragmentProgram.fromAsset('shaders/wave.frag');
    final shader = program.fragmentShader();
    shader.setFloat(119, 0);
    expect(() => shader.setFloat(120, 0), throwsRangeError);
    shader.dispose();
  });
}
