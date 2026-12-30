import 'dart:io';

import 'package:cribbage_club/src/rust/frb_generated.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show ExternalLibrary;

/// The engine built for this machine by `cargo build --release` in `engine/`,
/// or null when it hasn't been built.
String? get hostEngineLibrary {
  for (final name in [
    'libcribbage_engine.dylib',
    'libcribbage_engine.so',
    'cribbage_engine.dll',
  ]) {
    final file = File('../engine/target/release/$name');
    if (file.existsSync()) return file.absolute.path;
  }
  return null;
}

/// Skip reason for tests that need the engine, or null to run them.
String? get skipWithoutEngine => hostEngineLibrary == null
    ? 'Run `cargo build --release` in engine/ first'
    : null;

Future<void> loadHostEngine() async {
  final path = hostEngineLibrary;
  if (path == null) return;
  await RustLib.init(externalLibrary: ExternalLibrary.open(path));
}
