import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

// Minimal, zero-conflict ONNX Runtime C API (`OrtApi`) FFI bindings reusing
// the `onnxruntime` runtime already statically linked by `sherpa_onnx`.
//
// Vtable slot indices are ABI-frozen since ONNX Runtime v1.10 (`ORT_API_VERSION
// >= 10`) and verified against `onnxruntime_c_api.h`:
//   2: GetErrorMessage
//   3: CreateEnv
//   7: CreateSession
//   9: Run
//  10: CreateSessionOptions
//  23: SetSessionGraphOptimizationLevel
//  24: SetIntraOpNumThreads
//  49: CreateTensorWithDataAsOrtValue
//  51: GetTensorMutableData
//  69: CreateCpuMemoryInfo
//  92: ReleaseEnv
//  93: ReleaseStatus
//  94: ReleaseMemoryInfo
//  95: ReleaseSession
//  96: ReleaseValue
// 100: ReleaseSessionOptions

typedef _OrtGetApiBaseNative = ffi.Pointer<ffi.Pointer<ffi.Void>> Function();
typedef _OrtGetApiBaseDart = ffi.Pointer<ffi.Pointer<ffi.Void>> Function();

typedef _GetApiNative = ffi.Pointer<ffi.Pointer<ffi.Void>> Function(ffi.Uint32);
typedef _GetApiDart = ffi.Pointer<ffi.Pointer<ffi.Void>> Function(int);

typedef _GetErrorMessageNative = ffi.Pointer<Utf8> Function(
  ffi.Pointer<ffi.Void>,
);
typedef _GetErrorMessageDart = ffi.Pointer<Utf8> Function(
  ffi.Pointer<ffi.Void>,
);

typedef _CreateEnvNative = ffi.Pointer<ffi.Void> Function(
  ffi.Int32,
  ffi.Pointer<Utf8>,
  ffi.Pointer<ffi.Pointer<ffi.Void>>,
);
typedef _CreateEnvDart = ffi.Pointer<ffi.Void> Function(
  int,
  ffi.Pointer<Utf8>,
  ffi.Pointer<ffi.Pointer<ffi.Void>>,
);

typedef _CreateSessionOptionsNative = ffi.Pointer<ffi.Void> Function(
  ffi.Pointer<ffi.Pointer<ffi.Void>>,
);
typedef _CreateSessionOptionsDart = ffi.Pointer<ffi.Void> Function(
  ffi.Pointer<ffi.Pointer<ffi.Void>>,
);

typedef _SetSessionOptIntNative = ffi.Pointer<ffi.Void> Function(
  ffi.Pointer<ffi.Void>,
  ffi.Int32,
);
typedef _SetSessionOptIntDart = ffi.Pointer<ffi.Void> Function(
  ffi.Pointer<ffi.Void>,
  int,
);

typedef _CreateSessionNative = ffi.Pointer<ffi.Void> Function(
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<Utf8>,
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<ffi.Pointer<ffi.Void>>,
);
typedef _CreateSessionDart = ffi.Pointer<ffi.Void> Function(
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<Utf8>,
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<ffi.Pointer<ffi.Void>>,
);

typedef _CreateCpuMemoryInfoNative = ffi.Pointer<ffi.Void> Function(
  ffi.Int32,
  ffi.Int32,
  ffi.Pointer<ffi.Pointer<ffi.Void>>,
);
typedef _CreateCpuMemoryInfoDart = ffi.Pointer<ffi.Void> Function(
  int,
  int,
  ffi.Pointer<ffi.Pointer<ffi.Void>>,
);

typedef _CreateTensorWithDataNative = ffi.Pointer<ffi.Void> Function(
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<ffi.Void>,
  ffi.Size,
  ffi.Pointer<ffi.Int64>,
  ffi.Size,
  ffi.Int32,
  ffi.Pointer<ffi.Pointer<ffi.Void>>,
);
typedef _CreateTensorWithDataDart = ffi.Pointer<ffi.Void> Function(
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<ffi.Void>,
  int,
  ffi.Pointer<ffi.Int64>,
  int,
  int,
  ffi.Pointer<ffi.Pointer<ffi.Void>>,
);

typedef _RunNative = ffi.Pointer<ffi.Void> Function(
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<ffi.Pointer<Utf8>>,
  ffi.Pointer<ffi.Pointer<ffi.Void>>,
  ffi.Size,
  ffi.Pointer<ffi.Pointer<Utf8>>,
  ffi.Size,
  ffi.Pointer<ffi.Pointer<ffi.Void>>,
);
typedef _RunDart = ffi.Pointer<ffi.Void> Function(
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<ffi.Pointer<Utf8>>,
  ffi.Pointer<ffi.Pointer<ffi.Void>>,
  int,
  ffi.Pointer<ffi.Pointer<Utf8>>,
  int,
  ffi.Pointer<ffi.Pointer<ffi.Void>>,
);

typedef _GetTensorMutableDataNative = ffi.Pointer<ffi.Void> Function(
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<ffi.Pointer<ffi.Void>>,
);
typedef _GetTensorMutableDataDart = ffi.Pointer<ffi.Void> Function(
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<ffi.Pointer<ffi.Void>>,
);

typedef _ReleaseNative = ffi.Void Function(ffi.Pointer<ffi.Void>);
typedef _ReleaseDart = void Function(ffi.Pointer<ffi.Void>);

/// Tensor element types matching `ONNXTensorElementDataType`.
abstract final class OrtTensorDataType {
  static const int float32 = 1;
  static const int int64 = 7;
}

/// Lightweight wrapper around the `OrtApi` C vtable already loaded into the
/// process by `sherpa_onnx`.
class OrtFfiApi {
  OrtFfiApi._(ffi.Pointer<ffi.Pointer<ffi.Void>> apiTable)
    : _getErrorMessage = _fn<ffi.NativeFunction<_GetErrorMessageNative>>(
        apiTable,
        2,
      ).asFunction<_GetErrorMessageDart>(),
      _createEnv = _fn<ffi.NativeFunction<_CreateEnvNative>>(
        apiTable,
        3,
      ).asFunction<_CreateEnvDart>(),
      _createSession = _fn<ffi.NativeFunction<_CreateSessionNative>>(
        apiTable,
        7,
      ).asFunction<_CreateSessionDart>(),
      _run = _fn<ffi.NativeFunction<_RunNative>>(
        apiTable,
        9,
      ).asFunction<_RunDart>(),
      _createSessionOptions =
          _fn<ffi.NativeFunction<_CreateSessionOptionsNative>>(
        apiTable,
        10,
      ).asFunction<_CreateSessionOptionsDart>(),
      _setGraphOptLevel = _fn<ffi.NativeFunction<_SetSessionOptIntNative>>(
        apiTable,
        23,
      ).asFunction<_SetSessionOptIntDart>(),
      _setIntraOpThreads = _fn<ffi.NativeFunction<_SetSessionOptIntNative>>(
        apiTable,
        24,
      ).asFunction<_SetSessionOptIntDart>(),
      _createTensorWithData =
          _fn<ffi.NativeFunction<_CreateTensorWithDataNative>>(
        apiTable,
        49,
      ).asFunction<_CreateTensorWithDataDart>(),
      _getTensorMutableData =
          _fn<ffi.NativeFunction<_GetTensorMutableDataNative>>(
        apiTable,
        51,
      ).asFunction<_GetTensorMutableDataDart>(),
      _createCpuMemoryInfo =
          _fn<ffi.NativeFunction<_CreateCpuMemoryInfoNative>>(
        apiTable,
        69,
      ).asFunction<_CreateCpuMemoryInfoDart>(),
      _releaseEnv = _fn<ffi.NativeFunction<_ReleaseNative>>(
        apiTable,
        92,
      ).asFunction<_ReleaseDart>(),
      _releaseStatus = _fn<ffi.NativeFunction<_ReleaseNative>>(
        apiTable,
        93,
      ).asFunction<_ReleaseDart>(),
      _releaseMemoryInfo = _fn<ffi.NativeFunction<_ReleaseNative>>(
        apiTable,
        94,
      ).asFunction<_ReleaseDart>(),
      _releaseSession = _fn<ffi.NativeFunction<_ReleaseNative>>(
        apiTable,
        95,
      ).asFunction<_ReleaseDart>(),
      _releaseValue = _fn<ffi.NativeFunction<_ReleaseNative>>(
        apiTable,
        96,
      ).asFunction<_ReleaseDart>(),
      _releaseSessionOptions = _fn<ffi.NativeFunction<_ReleaseNative>>(
        apiTable,
        100,
      ).asFunction<_ReleaseDart>();

  final _GetErrorMessageDart _getErrorMessage;
  final _CreateEnvDart _createEnv;
  final _CreateSessionDart _createSession;
  final _RunDart _run;
  final _CreateSessionOptionsDart _createSessionOptions;
  final _SetSessionOptIntDart _setGraphOptLevel;
  final _SetSessionOptIntDart _setIntraOpThreads;
  final _CreateTensorWithDataDart _createTensorWithData;
  final _GetTensorMutableDataDart _getTensorMutableData;
  final _CreateCpuMemoryInfoDart _createCpuMemoryInfo;
  final _ReleaseDart _releaseEnv;
  final _ReleaseDart _releaseStatus;
  final _ReleaseDart _releaseMemoryInfo;
  final _ReleaseDart _releaseSession;
  final _ReleaseDart _releaseValue;
  final _ReleaseDart _releaseSessionOptions;

  static ffi.Pointer<T> _fn<T extends ffi.NativeType>(
    ffi.Pointer<ffi.Pointer<ffi.Void>> table,
    int slot,
  ) {
    return table[slot].cast<T>();
  }

  /// Attempts to resolve `OrtGetApiBase` from the current process (iOS/macOS
  /// static link via `sherpa_onnx`) or `libonnxruntime.so` (Android/Linux).
  /// Returns `null` if ONNX Runtime C API is unavailable.
  static OrtFfiApi? tryLoad({int requestedApiVersion = 10}) {
    final libs = <ffi.DynamicLibrary>[];
    if (Platform.isIOS || Platform.isMacOS) {
      libs.add(ffi.DynamicLibrary.process());
    } else if (Platform.isAndroid || Platform.isLinux) {
      try {
        libs.add(ffi.DynamicLibrary.open('libonnxruntime.so'));
      } catch (_) {}
      try {
        libs.add(ffi.DynamicLibrary.process());
      } catch (_) {}
    }

    for (final lib in libs) {
      try {
        final getApiBase = lib
            .lookup<ffi.NativeFunction<_OrtGetApiBaseNative>>('OrtGetApiBase')
            .asFunction<_OrtGetApiBaseDart>();
        final basePtr = getApiBase();
        if (basePtr == ffi.nullptr) {
          continue;
        }
        final getApi = basePtr[0]
            .cast<ffi.NativeFunction<_GetApiNative>>()
            .asFunction<_GetApiDart>();
        final apiPtr = getApi(requestedApiVersion);
        if (apiPtr == ffi.nullptr) {
          continue;
        }
        return OrtFfiApi._(apiPtr);
      } catch (_) {
        continue;
      }
    }
    return null;
  }

  void _checkStatus(ffi.Pointer<ffi.Void> status, String op) {
    if (status == ffi.nullptr) {
      return;
    }
    final msgPtr = _getErrorMessage(status);
    final msg = msgPtr == ffi.nullptr ? 'unknown error' : msgPtr.toDartString();
    _releaseStatus(status);
    throw StateError('ONNX Runtime $op failed: $msg');
  }

  /// Creates an inference session for [modelPath] on CPU with [numThreads].
  OrtFfiSession createSession(String modelPath, {int numThreads = 2}) {
    final envOut = calloc<ffi.Pointer<ffi.Void>>();
    final optsOut = calloc<ffi.Pointer<ffi.Void>>();
    final sessOut = calloc<ffi.Pointer<ffi.Void>>();
    final memOut = calloc<ffi.Pointer<ffi.Void>>();
    final logId = 'shutianxia_g2pw'.toNativeUtf8();
    final pathUtf8 = modelPath.toNativeUtf8();

    ffi.Pointer<ffi.Void> env = ffi.nullptr;
    ffi.Pointer<ffi.Void> opts = ffi.nullptr;
    ffi.Pointer<ffi.Void> sess = ffi.nullptr;
    ffi.Pointer<ffi.Void> mem = ffi.nullptr;

    try {
      // ORT_LOGGING_LEVEL_ERROR = 3
      _checkStatus(_createEnv(3, logId, envOut), 'CreateEnv');
      env = envOut.value;

      _checkStatus(_createSessionOptions(optsOut), 'CreateSessionOptions');
      opts = optsOut.value;

      // ORT_ENABLE_ALL = 99
      _checkStatus(_setGraphOptLevel(opts, 99), 'SetGraphOptimizationLevel');
      _checkStatus(
        _setIntraOpThreads(opts, numThreads.clamp(1, 4)),
        'SetIntraOpNumThreads',
      );

      _checkStatus(_createSession(env, pathUtf8, opts, sessOut), 'CreateSession');
      sess = sessOut.value;

      // OrtArenaAllocator = 0, OrtMemTypeDefault = 0
      _checkStatus(_createCpuMemoryInfo(0, 0, memOut), 'CreateCpuMemoryInfo');
      mem = memOut.value;

      _releaseSessionOptions(opts);
      opts = ffi.nullptr;

      return OrtFfiSession._(
        api: this,
        env: env,
        session: sess,
        memoryInfo: mem,
      );
    } catch (_) {
      if (mem != ffi.nullptr) _releaseMemoryInfo(mem);
      if (sess != ffi.nullptr) _releaseSession(sess);
      if (opts != ffi.nullptr) _releaseSessionOptions(opts);
      if (env != ffi.nullptr) _releaseEnv(env);
      rethrow;
    } finally {
      calloc.free(envOut);
      calloc.free(optsOut);
      calloc.free(sessOut);
      calloc.free(memOut);
      calloc.free(logId);
      calloc.free(pathUtf8);
    }
  }
}

/// Specification for a single CPU input tensor passed to [OrtFfiSession.runFloatOutput].
class OrtInputTensor {
  OrtInputTensor.int64({
    required this.name,
    required this.shape,
    required Int64List data,
  }) : dataType = OrtTensorDataType.int64,
       int64Data = data,
       float32Data = null;

  OrtInputTensor.float32({
    required this.name,
    required this.shape,
    required Float32List data,
  }) : dataType = OrtTensorDataType.float32,
       int64Data = null,
       float32Data = data;

  final String name;
  final List<int> shape;
  final int dataType;
  final Int64List? int64Data;
  final Float32List? float32Data;
}

/// Active ONNX Runtime session managed inside a worker Isolate.
class OrtFfiSession {
  OrtFfiSession._({
    required this._api,
    required this._env,
    required this._session,
    required this._memoryInfo,
  });

  final OrtFfiApi _api;
  ffi.Pointer<ffi.Void> _env;
  ffi.Pointer<ffi.Void> _session;
  ffi.Pointer<ffi.Void> _memoryInfo;

  bool get isDisposed => _session == ffi.nullptr;

  /// Runs the session with [inputs] and extracts [outputElementCount] float32
  /// values from the single output tensor named [outputName].
  Float32List runFloatOutput({
    required List<OrtInputTensor> inputs,
    required String outputName,
    required int outputElementCount,
  }) {
    if (isDisposed) {
      throw StateError('OrtFfiSession has been disposed.');
    }

    final inputCount = inputs.length;
    final inputNamesPtr = calloc<ffi.Pointer<Utf8>>(inputCount);
    final inputValuesPtr = calloc<ffi.Pointer<ffi.Void>>(inputCount);
    final outputNameUtf8 = outputName.toNativeUtf8();
    final outputNamesPtr = calloc<ffi.Pointer<Utf8>>(1);
    final outputValuesPtr = calloc<ffi.Pointer<ffi.Void>>(1);
    outputNamesPtr[0] = outputNameUtf8;
    outputValuesPtr[0] = ffi.nullptr;

    final allocatedBuffers = <ffi.Pointer<ffi.NativeType>>[];
    final createdOrtValues = <ffi.Pointer<ffi.Void>>[];

    try {
      for (var i = 0; i < inputCount; i++) {
        final spec = inputs[i];
        final nameUtf8 = spec.name.toNativeUtf8();
        allocatedBuffers.add(nameUtf8);
        inputNamesPtr[i] = nameUtf8;

        final shapePtr = calloc<ffi.Int64>(spec.shape.length);
        allocatedBuffers.add(shapePtr);
        for (var d = 0; d < spec.shape.length; d++) {
          shapePtr[d] = spec.shape[d];
        }

        late final ffi.Pointer<ffi.Void> dataPtr;
        late final int byteLen;
        if (spec.dataType == OrtTensorDataType.int64) {
          final src = spec.int64Data!;
          final buf = calloc<ffi.Int64>(src.length);
          allocatedBuffers.add(buf);
          buf.asTypedList(src.length).setAll(0, src);
          dataPtr = buf.cast<ffi.Void>();
          byteLen = src.length * 8;
        } else {
          final src = spec.float32Data!;
          final buf = calloc<ffi.Float>(src.length);
          allocatedBuffers.add(buf);
          buf.asTypedList(src.length).setAll(0, src);
          dataPtr = buf.cast<ffi.Void>();
          byteLen = src.length * 4;
        }

        final valOut = calloc<ffi.Pointer<ffi.Void>>();
        allocatedBuffers.add(valOut);
        _api._checkStatus(
          _api._createTensorWithData(
            _memoryInfo,
            dataPtr,
            byteLen,
            shapePtr,
            spec.shape.length,
            spec.dataType,
            valOut,
          ),
          'CreateTensorWithDataAsOrtValue(${spec.name})',
        );
        final ortVal = valOut.value;
        createdOrtValues.add(ortVal);
        inputValuesPtr[i] = ortVal;
      }

      _api._checkStatus(
        _api._run(
          _session,
          ffi.nullptr,
          inputNamesPtr,
          inputValuesPtr,
          inputCount,
          outputNamesPtr,
          1,
          outputValuesPtr,
        ),
        'Run',
      );

      final outVal = outputValuesPtr[0];
      if (outVal == ffi.nullptr) {
        throw StateError('ONNX Runtime returned null output tensor.');
      }
      createdOrtValues.add(outVal);

      final rawDataOut = calloc<ffi.Pointer<ffi.Void>>();
      allocatedBuffers.add(rawDataOut);
      _api._checkStatus(
        _api._getTensorMutableData(outVal, rawDataOut),
        'GetTensorMutableData',
      );
      final floatPtr = rawDataOut.value.cast<ffi.Float>();
      final result = Float32List(outputElementCount);
      result.setAll(0, floatPtr.asTypedList(outputElementCount));
      return result;
    } finally {
      for (final v in createdOrtValues) {
        if (v != ffi.nullptr) {
          _api._releaseValue(v);
        }
      }
      for (final ptr in allocatedBuffers) {
        calloc.free(ptr);
      }
      calloc.free(inputNamesPtr);
      calloc.free(inputValuesPtr);
      calloc.free(outputNameUtf8);
      calloc.free(outputNamesPtr);
      calloc.free(outputValuesPtr);
    }
  }

  void dispose() {
    if (_memoryInfo != ffi.nullptr) {
      _api._releaseMemoryInfo(_memoryInfo);
      _memoryInfo = ffi.nullptr;
    }
    if (_session != ffi.nullptr) {
      _api._releaseSession(_session);
      _session = ffi.nullptr;
    }
    if (_env != ffi.nullptr) {
      _api._releaseEnv(_env);
      _env = ffi.nullptr;
    }
  }
}
