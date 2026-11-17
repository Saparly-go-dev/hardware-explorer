import 'package:flutter/material.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

import '../models/hardware_item.dart';

/// Интерактивный 3D-просмотр модели (вращение, зум) с опциональным AR.
///
/// Под капотом — веб-компонент Google `<model-viewer>` во WebView.
/// AR: Android — Scene Viewer / WebXR (нужен ARCore),
///     iOS — AR Quick Look (нужна .usdz-модель в [HardwareItem.iosModel]).
class HardwareModelView extends StatelessWidget {
  const HardwareModelView({
    super.key,
    required this.item,
    this.enableAr = false,
    this.autoRotate = true,
  });

  final HardwareItem item;
  final bool enableAr;
  final bool autoRotate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ModelViewer(
      // Ключ гарантирует пересоздание WebView при смене модели.
      key: ValueKey('${item.id}-$enableAr'),
      src: item.model,
      iosSrc: item.iosModel,
      alt: '3D-модель: ${item.fullName}',
      backgroundColor: scheme.surfaceContainerHighest,
      cameraControls: true,
      autoRotate: autoRotate,
      autoRotateDelay: 1500,
      rotationPerSecond: '20deg',
      shadowIntensity: 1,
      shadowSoftness: 0.8,
      exposure: 1.1,
      environmentImage: 'neutral',
      interactionPrompt: InteractionPrompt.auto,
      ar: enableAr,
      arModes: const ['scene-viewer', 'webxr', 'quick-look'],
      arScale: ArScale.fixed, // реальный размер: модели в метрах
      arPlacement: ArPlacement.floor,
      debugLogging: false,
    );
  }
}
