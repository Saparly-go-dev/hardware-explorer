import 'dart:async';

import 'package:flutter/material.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

import '../models/hardware_item.dart';

/// Интерактивный 3D-просмотр модели (вращение, зум) с опциональным AR.
///
/// Под капотом — веб-компонент Google `<model-viewer>` во WebView.
/// AR: Android — Scene Viewer / WebXR (нужен ARCore),
///     iOS — AR Quick Look (нужна .usdz-модель в [HardwareItem.iosModel]).
class HardwareModelView extends StatefulWidget {
  const HardwareModelView({
    super.key,
    required this.item,
    this.enableAr = false,
    this.autoRotate = true,
  });

  final HardwareItem item;
  final bool enableAr;
  final bool autoRotate;

  String get _source => enableAr ? item.arModel ?? item.model : item.model;
  String? get _local =>
      item.model.startsWith('assets/') ? item.model : item.bundledModel;

  @override
  State<HardwareModelView> createState() => _ViewerState();
}

enum _LoadState { loading, ready, error }

class _ViewerState extends State<HardwareModelView> {
  int attempt = 0;
  bool useLocal = false;
  _LoadState status = _LoadState.loading;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    startTimer();
  }

  @override
  void didUpdateWidget(HardwareModelView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id ||
        oldWidget._source != widget._source ||
        oldWidget._local != widget._local ||
        oldWidget.enableAr != widget.enableAr ||
        oldWidget.item.iosModel != widget.item.iosModel) {
      resetAttempt(local: false);
    }
  }

  void startTimer() {
    timer?.cancel();
    final current = attempt;
    timer = Timer(
      const Duration(seconds: 30),
      () => finish(current, _LoadState.error),
    );
  }

  void finish(int current, _LoadState result) {
    if (!mounted || current != attempt || status == result) return;
    timer?.cancel();
    setState(() => status = result);
  }

  void resetAttempt({required bool local}) {
    attempt++;
    useLocal = local;
    status = _LoadState.loading;
    startTimer();
  }

  void restart({required bool local}) =>
      setState(() => resetAttempt(local: local));

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = attempt;
    final canUseLocal =
        widget._local != null && widget._local != widget._source && !useLocal;
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        ModelViewer(
          key: ValueKey(current),
          src: useLocal ? widget._local! : widget._source,
          relatedJs: """
        const viewer = document.querySelector('model-viewer');
        const ready = () => HardwareModel.postMessage('ready');
        viewer.addEventListener('load', ready);
        viewer.addEventListener('error', () => HardwareModel.postMessage('error'));
        if (viewer.loaded) ready();
      """,
          javascriptChannels: {
            JavascriptChannel(
              'HardwareModel',
              onMessageReceived: (message) {
                if (message.message == 'ready') {
                  finish(current, _LoadState.ready);
                } else if (message.message == 'error') {
                  finish(current, _LoadState.error);
                }
              },
            ),
          },
          iosSrc: widget.item.iosModel,
          alt: '3D-модель: ${widget.item.fullName}',
          backgroundColor: scheme.surfaceContainerHighest,
          cameraControls: true,
          autoRotate: widget.autoRotate,
          autoRotateDelay: 1500,
          rotationPerSecond: '20deg',
          shadowIntensity: 1,
          shadowSoftness: 0.8,
          exposure: 1.1,
          environmentImage: 'neutral',
          interactionPrompt: InteractionPrompt.auto,
          ar: widget.enableAr && !useLocal,
          arModes: const ['scene-viewer', 'webxr', 'quick-look'],
          arScale: ArScale.fixed, // реальный размер: модели в метрах
          arPlacement: ArPlacement.floor,
          debugLogging: false,
        ),
        if (status == _LoadState.loading)
          const Align(
            alignment: Alignment.topCenter,
            child: LinearProgressIndicator(
              semanticsLabel: 'Загрузка 3D-модели',
            ),
          ),
        if (status == _LoadState.error)
          ColoredBox(
            color: scheme.surfaceContainerHighest,
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Не удалось загрузить 3D-модель',
                      textAlign: TextAlign.center,
                    ),
                    if (canUseLocal)
                      FilledButton(
                        onPressed: () => restart(local: true),
                        child: const Text('Открыть встроенную модель'),
                      ),
                    TextButton(
                      onPressed: () => restart(local: useLocal),
                      child: const Text('Повторить'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (useLocal && status == _LoadState.ready)
          Align(
            alignment: Alignment.topCenter,
            child: TextButton.icon(
              onPressed: () => restart(local: false),
              icon: const Icon(Icons.cloud_sync_outlined),
              label: const Text('Загрузить исходную модель'),
            ),
          ),
      ],
    );
  }
}
