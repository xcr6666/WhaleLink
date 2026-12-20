import 'engine_api.dart';
import 'engine_factory_stub.dart' if (dart.library.io) 'engine_factory_io.dart' as impl;

RustDeskEngineBase get sharedRustDeskEngine => impl.sharedEngine;
