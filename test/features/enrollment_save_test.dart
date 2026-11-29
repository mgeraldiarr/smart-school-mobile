import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_school_mobile/features/admin/enrollment/enrollment_save_controller.dart';

void main() {
  late List<List<List<double>>> sent;
  late bool nextResult;
  Completer<void>? gate;

  EnrollmentSaveController make() => EnrollmentSaveController(
    save: (embeddings) async {
      sent.add(embeddings);
      await gate?.future;
      return nextResult;
    },
  );

  void addThree(EnrollmentSaveController c) {
    for (var i = 0; i < 3; i++) {
      c.addSample(List.filled(192, i / 10), Uint8List(0));
    }
  }

  setUp(() {
    sent = [];
    nextResult = true;
    gate = null;
  });

  test('gagal menyimpan: sampel tetap ada dan bisa dicoba lagi', () async {
    final c = make();
    addThree(c);
    nextResult = false;

    expect(await c.submit(), isFalse);

    expect(c.samples.length, 3);
    expect(c.saved, isFalse);
    expect(c.canRetry, isTrue);

    nextResult = true;
    expect(await c.submit(), isTrue);
    expect(c.saved, isTrue);
    expect(sent.length, 2);
    expect(sent.last.length, 3);
  });

  test('submit dua kali bersamaan hanya menyimpan sekali', () async {
    final c = make();
    addThree(c);
    gate = Completer<void>();

    final first = c.submit();
    final second = await c.submit();
    expect(c.isSaving, isTrue);
    gate!.complete();

    expect(second, isFalse);
    expect(await first, isTrue);
    expect(sent.length, 1);
  });

  test('clear membuang sampel (alur diulang dari awal)', () {
    final c = make();
    addThree(c);

    c.clear();

    expect(c.samples, isEmpty);
    expect(c.canRetry, isFalse);
  });
}
