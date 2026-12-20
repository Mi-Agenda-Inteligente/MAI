import 'package:flutter_test/flutter_test.dart';
import 'package:mai/main.dart';

import 'helpers/fakes.dart';

void main() {
  testWidgets('MaiApp arranca en la pantalla de login del alumno',
      (tester) async {
    await tester.pumpWidget(MaiApp(api: FakeApiClient()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('¡Hola! ¿Quién eres?'), findsOneWidget);
    expect(find.text('Con mi usuario'), findsOneWidget);
  });
}
