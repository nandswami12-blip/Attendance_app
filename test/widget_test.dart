import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nand_kishor_mandal_loyadham/core/widgets/mandal_logo.dart';

void main() {
  testWidgets('MandalLogo renders official asset image', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(child: MandalLogo(size: 120)),
        ),
      ),
    );

    expect(find.byType(Image), findsOneWidget);
  });
}
