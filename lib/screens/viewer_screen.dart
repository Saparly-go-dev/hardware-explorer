import 'package:flutter/material.dart';

import '../models/hardware_item.dart';
import '../widgets/hardware_model_view.dart';

/// Полноэкранный 3D-просмотр с кнопкой AR (появляется внутри model-viewer,
/// если устройство поддерживает дополненную реальность).
class ViewerScreen extends StatefulWidget {
  const ViewerScreen({super.key, required this.item});

  final HardwareItem item;

  @override
  State<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends State<ViewerScreen> {
  bool useAr = true;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final separateAr = item.arModel != null && item.arModel != item.model;
    return Scaffold(
      appBar: AppBar(
        title: Text(item.fullName),
        actions: [
          if (separateAr)
            TextButton(
              onPressed: () => setState(() => useAr = !useAr),
              child: Text(useAr ? 'Открыть 3D' : 'Открыть AR'),
            ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: HardwareModelView(item: item, enableAr: useAr),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const Icon(Icons.touch_app),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Вращайте модель одним пальцем, масштабируйте двумя. '
                        '${useAr ? "Если доступен значок AR, нажмите его для размещения в комнате." : ""}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
