import 'dart:ffi';
import 'dart:io';

class NativeLibraryProbeResult {
  const NativeLibraryProbeResult({
    required this.available,
    this.path,
    this.symbols = const [],
    this.error,
  });

  final bool available;
  final String? path;
  final List<String> symbols;
  final String? error;
}

/// 探测本机已编译的 RustDesk 独立引擎动态库，并用 dart:ffi 校验关键符号。
class NativeLibraryProbe {
  static const List<String> macCandidates = [
    '../rustdesk/target/release/librustdesk.dylib',
    '../rustdesk/target/release/liblibrustdesk.dylib',
    'rustdesk/target/release/librustdesk.dylib',
  ];

  static const List<String> windowsCandidates = [
    r'..\rustdesk\target\release\librustdesk.dll',
    r'rustdesk\target\release\librustdesk.dll',
    'librustdesk.dll',
  ];

  static const List<String> linuxCandidates = [
    '../rustdesk/target/release/librustdesk.so',
    'rustdesk/target/release/librustdesk.so',
    'librustdesk.so',
  ];

  /// 所有候选路径，优先环境变量覆盖、应用包内嵌路径，再回退开发目录。
  static List<String> candidatePaths() {
    final paths = <String>[];
    final env = Platform.environment['WHALELINK_ENGINE_DYLIB'];
    if (env != null && env.trim().isNotEmpty) {
      paths.add(env.trim());
    }
    if (Platform.isMacOS) {
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      paths.addAll([
        '$exeDir/../Frameworks/librustdesk.dylib',
        '$exeDir/../Resources/librustdesk.dylib',
        ...macCandidates,
      ]);
    } else if (Platform.isWindows) {
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      paths.addAll([
        '$exeDir\\librustdesk.dll',
        ...windowsCandidates,
      ]);
    } else if (Platform.isLinux) {
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      paths.addAll([
        '$exeDir/lib/librustdesk.so',
        '$exeDir/librustdesk.so',
        ...linuxCandidates,
      ]);
    } else if (Platform.isAndroid) {
      paths.add('librustdesk.so');
    }
    return paths;
  }

  static DynamicLibrary _openLibrary() {
    if (Platform.isIOS) {
      // iOS 静态链接进可执行文件。
      return DynamicLibrary.process();
    }
    final errors = <String>[];
    for (final candidate in candidatePaths()) {
      try {
        if (!Platform.isAndroid) {
          final file = File(candidate);
          if (!file.existsSync()) {
            errors.add('$candidate: missing');
            continue;
          }
          return DynamicLibrary.open(file.absolute.path);
        }
        return DynamicLibrary.open(candidate);
      } catch (e) {
        errors.add('$candidate: $e');
      }
    }
    throw StateError('找不到可用的 RustDesk 引擎动态库: ${errors.join('; ')}');
  }

  static NativeLibraryProbeResult probe({List<String>? paths}) {
    if (paths != null) {
      final errors = <String>[];
      for (final candidate in paths) {
        final file = File(candidate);
        if (!file.existsSync()) {
          errors.add('$candidate: missing');
          continue;
        }
        try {
          final library = DynamicLibrary.open(file.absolute.path);
          final found = _lookupSymbols(library);
          return NativeLibraryProbeResult(available: true, path: file.absolute.path, symbols: found);
        } catch (e) {
          errors.add('$candidate: $e');
        }
      }
      return NativeLibraryProbeResult(available: false, error: errors.join('; '));
    }
    try {
      final library = _openLibrary();
      final found = _lookupSymbols(library);
      String? path;
      if (Platform.isAndroid) {
        // Android 的 jniLibs 通过 soname 由系统 linker 加载，路径即库名。
        path = 'librustdesk.so';
      } else if (!Platform.isIOS) {
        for (final candidate in candidatePaths()) {
          if (File(candidate).existsSync()) {
            path = File(candidate).absolute.path;
            break;
          }
        }
      }
      return NativeLibraryProbeResult(available: true, path: path, symbols: found);
    } catch (e) {
      return NativeLibraryProbeResult(available: false, error: e.toString());
    }
  }

  static List<String> _lookupSymbols(DynamicLibrary library) {
    final found = <String>[];
    for (final symbol in ['wire_main_init', 'rustdesk_core_main', 'wire_main_init_input_source']) {
      try {
        library.lookup<NativeFunction<Void Function()>>(symbol);
        found.add(symbol);
      } catch (_) {
        // 记录可找到的符号；主流程会再检查 wire_main_init。
      }
    }
    if (found.isEmpty) {
      throw StateError('动态库缺少 RustDesk FFI 符号');
    }
    return found;
  }
}
