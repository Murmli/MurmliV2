import 'package:app/app/features/shopping_list/models/sharing/members/shopping_list_member.dart';
import 'package:app/app/features/shopping_list/views/sharing/members/shopping_list_member_circles.dart';
import 'package:app/app/ui_kit/components/people/person_circle.dart';
import 'package:app/app/ui_kit/foundations/app_person_colors.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../../helpers/pump/pump_view.dart';

void main() {
  testWidgets('ShoppingListMemberCircles puts the own person last without a '
      'color and repeats the colors after six others', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpView(
      tester,
      ShoppingListMemberCircles(
        members: [
          const ShoppingListMember(
            id: 'own',
            name: 'Zoe',
            isOwner: true,
            isOwn: true,
            isOwnershipOffered: false,
            colorIndex: null,
          ),
          for (final (index, name) in const [
            'Anna',
            'Ben',
            'Clara',
            'David',
            'Emil',
            'Fritz',
            '',
          ].indexed)
            ShoppingListMember(
              id: 'member-$index',
              name: name,
              isOwner: false,
              isOwn: false,
              isOwnershipOffered: false,
              colorIndex: index,
            ),
        ],
      ),
    );

    expect(
      [
        for (final circle in tester.widgetList<PersonCircle>(
          find.byType(PersonCircle),
        ))
          circle.color,
      ],
      [...PersonColor.values, PersonColor.values.first, null],
    );
    expect(
      find.bySemanticsLabel(
        'Mitglieder: Anna, Ben, Clara, David, Emil, Fritz, ohne Namen, Zoe',
      ),
      findsOneWidget,
    );
    handle.dispose();
  });
}
