import 'key_value_store.dart';
import 'settings_store_stub.dart' if (dart.library.io) 'settings_store_io.dart' as impl;

export 'key_value_store.dart';

KeyValueStore createKeyValueStore() => impl.createStore();
