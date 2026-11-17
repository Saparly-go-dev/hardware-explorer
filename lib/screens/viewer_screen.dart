import 'package:flutter/material.dart';

import '../models/hardware_item.dart';
import '../widgets/hardware_model_view.dart';

/// Полноэкранный 3D-просмотр с кнопкой AR (появляется внутри model-viewer,
/// если устройство поддерживает дополненную реальность).
class ViewerScreen extends StatelessWidget {
  const ViewerScreen({super.key, required this.item});

  final HardwareItem item;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(item.fullName)),
      body: Stack(
        children: [
          Positioned.fill(child: HardwareModelView(item: item, enableAr: true)),
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  const Icon(Icons.touch_app),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Вращайте модель одним пальцем, масштабируйте двумя. '
                      'Нажмите значок AR, чтобы поставить комплектующее '
                      'в реальном размере на стол.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
