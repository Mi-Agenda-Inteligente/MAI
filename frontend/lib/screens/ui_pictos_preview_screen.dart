import 'package:flutter/material.dart';

import '../widgets/task_pictos.dart';
import '../widgets/ui_pictos.dart';

/// SOLO PARA REVISAR (depuración): enseña cada pictograma de la interfaz con
/// la palabra con la que se busca y el id de ARASAAC que sale. Si un dibujo no
/// se entiende, se anota su id bueno y se fija en ui_pictos.dart:
///   static const back = TaskPicto('Volver', id: 1234);
class UiPictosPreviewScreen extends StatelessWidget {
  /// Crea la pantalla de revisión de pictogramas de la interfaz.
  const UiPictosPreviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Pictogramas de la interfaz')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final picto in UiPictos.all)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    TaskPictoImage(picto, size: 80),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(picto.label, style: text.titleLarge),
                          Text(
                            'Búsqueda: ${picto.keyword}',
                            style: text.bodyMedium,
                          ),
                          // Id que devuelve ARASAAC (o el fijado a mano).
                          FutureBuilder<int?>(
                            future: picto.resolveId(),
                            builder: (context, snapshot) {
                              final String info;
                              if (snapshot.connectionState !=
                                  ConnectionState.done) {
                                info = 'Buscando...';
                              } else if (snapshot.data == null) {
                                info = 'Sin resultado';
                              } else {
                                info = 'id: ${snapshot.data}';
                              }
                              return Text(info, style: text.bodyMedium);
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
