import 'dart:ffi';
import 'package:flutter_test/flutter_test.dart';
import 'package:whalelink_app/engine/generated_bridge.dart';
import 'package:whalelink_app/engine/native_library.dart';

void main() {
  test('loads the compiled RustDesk engine dylib through dart:ffi', () {
    final result = NativeLibraryProbe.probe();
    expect(result.available, isTrue, reason: result.error);
    expect(result.symbols, contains('wire_main_init'));
    expect(result.symbols, contains('rustdesk_core_main'));
    expect(result.symbols, contains('wire_main_init_input_source'));
  });

  test('calls a real FFI function through the generated RustDesk bridge', () async {
    final result = NativeLibraryProbe.probe();
    expect(result.available, isTrue, reason: result.error);
    final library = DynamicLibrary.open(result.path!);
    final bind = RustdeskImpl(library);
    final version = await bind.mainGetVersion();
    // RustDesk's version string is not empty when the native core is callable.
    expect(version, isNotEmpty);
  });
}
