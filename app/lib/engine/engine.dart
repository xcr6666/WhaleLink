import '../models.dart';

/// 独立引擎连接参数（对应 RustDesk FFI 的连接入口）。
class EngineConnectRequest {
  const EngineConnectRequest({
    required this.code,
    required this.kind,
    required this.profile,
    this.password = '',
    this.watchOnly = false,
    this.forceRelay = false,
    this.options = const {},
  });

  final String code;
  final LaunchKind kind;
  final ServerProfile profile;
  final String password;
  final bool watchOnly;
  final bool forceRelay;
  final Map<String, String> options;
}

class EngineResult {
  const EngineResult.ok(this.message) : success = true;
  const EngineResult.error(this.message) : success = false;

  final bool success;
  final String message;
}

/// 鲸联自研壳与 RustDesk Rust 核心之间的唯一接口。
///
/// 后续由 RustDesk FFI（flutter_rust_bridge / C ABI）实现 `connect`、会话帧回调、
/// 键鼠注入、剪贴板、文件传输、终端、端口转发、隐私屏等；UI 层只依赖本接口。
abstract class RemoteEngine {
  Future<EngineResult> connect(EngineConnectRequest request);
  Future<void> disconnect();
  Future<void> updateTemporaryPassword();
}

/// 当前占位实现：说明独立引擎尚未接入，不启动任何外部 RustDesk.app。
class PendingRustDeskEngine implements RemoteEngine {
  const PendingRustDeskEngine();

  @override
  Future<EngineResult> connect(EngineConnectRequest request) async {
    return EngineResult.error(
      '独立 RustDesk 引擎尚未接入：${request.profile.name} · ${request.code}',
    );
  }

  @override
  Future<void> disconnect() async {}

  @override
  Future<void> updateTemporaryPassword() async {}
}
