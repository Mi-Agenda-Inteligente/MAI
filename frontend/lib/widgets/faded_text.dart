import 'package:flutter/material.dart';

/// Texto que, si es demasiado largo, solo enseña las primeras líneas: la parte
/// de abajo se desvanece (se hace transparente) y debajo aparecen unos puntos
/// suspensivos. Así un título muy largo no deja la pantalla enorme ni obliga a
/// encoger todo lo demás.
///
/// Si el texto cabe en [maxLines] líneas, se ve igual que un [Text] normal.
/// Para los lectores de pantalla el texto se lee siempre entero.
class FadedText extends StatelessWidget {
  /// Texto completo.
  final String text;

  /// Estilo del texto.
  final TextStyle? style;

  /// Alineación del texto.
  final TextAlign textAlign;

  /// Líneas que se enseñan como máximo antes de desvanecer el resto.
  final int maxLines;

  /// Crea un texto que se desvanece si pasa de [maxLines] líneas.
  const FadedText(
    this.text, {
    super.key,
    this.style,
    this.textAlign = TextAlign.start,
    this.maxLines = 3,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = DefaultTextStyle.of(context).style.merge(style);

    return LayoutBuilder(
      builder: (context, constraints) {
        // Sin un ancho conocido no se puede medir: se ve el texto normal.
        if (!constraints.hasBoundedWidth) {
          return Text(text, style: style, textAlign: textAlign);
        }

        // Se mide el texto con la escala de letra del usuario, para saber si
        // pasa de las líneas permitidas.
        final painter = TextPainter(
          text: TextSpan(text: text, style: effectiveStyle),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          textAlign: textAlign,
          maxLines: maxLines,
        )..layout(maxWidth: constraints.maxWidth);
        final overflows = painter.didExceedMaxLines;
        painter.dispose();

        if (!overflows) {
          return Text(text, style: style, textAlign: textAlign);
        }

        return Semantics(
          label: text,
          excludeSemantics: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: textAlign == TextAlign.center
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              // Las primeras líneas; la última se va quedando transparente.
              ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (rect) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.black, Colors.black, Colors.transparent],
                  stops: [0.0, 0.5, 1.0],
                ).createShader(rect),
                child: Text(
                  text,
                  style: style,
                  textAlign: textAlign,
                  maxLines: maxLines,
                  overflow: TextOverflow.clip,
                ),
              ),
              Text('...', style: style, textAlign: textAlign),
            ],
          ),
        );
      },
    );
  }
}