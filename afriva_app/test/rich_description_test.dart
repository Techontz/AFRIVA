// The tiny Markdown subset used by drama / episode descriptions.
import 'package:afriva_app/core/theme.dart';
import 'package:afriva_app/l10n/l10n.dart';
import 'package:afriva_app/widgets/rich_description.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) {
  AppTheme.init(useGoogleFonts: false);
  return MaterialApp(
    theme: AppTheme.dark,
    locale: const Locale('en'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates],
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

void main() {
  test('blocks: headings, bullets, paragraphs', () {
    final blocks = parseDescription(
      '## The story\r\n'
      'Asha returns to Zanzibar\n'
      'after ten years.\n'
      '\n\n'
      '- First **twist**\n'
      '- Second\n'
      'Closing line\n'
      '##    \n',
    );
    expect(blocks, const [
      DescBlock(DescBlockType.heading, 'The story'),
      DescBlock(DescBlockType.paragraph, 'Asha returns to Zanzibar after ten years.'),
      DescBlock(DescBlockType.bullet, 'First **twist**'),
      DescBlock(DescBlockType.bullet, 'Second'),
      DescBlock(DescBlockType.paragraph, 'Closing line'),
    ]);
    expect(parseDescription('   \n\n '), isEmpty);
  });

  test('inline bold and italic, unmatched markers stay literal', () {
    expect(parseInline('a **b** c *d* e'), const [
      InlineRun('a '),
      InlineRun('b', bold: true),
      InlineRun(' c '),
      InlineRun('d', italic: true),
      InlineRun(' e'),
    ]);
    expect(parseInline('**bold *it* more**'), const [
      InlineRun('bold ', bold: true),
      InlineRun('it', bold: true, italic: true),
      InlineRun(' more', bold: true),
    ]);
    expect(parseInline('5 * 3 = 15'), const [InlineRun('5 * 3 = 15')]);
    expect(parseInline('**open'), const [InlineRun('**open')]);
    expect(parseInline('<b>no html</b>'), const [InlineRun('<b>no html</b>')]);
  });

  testWidgets('renders text without markers', (tester) async {
    await tester.pumpWidget(_wrap(const RichDescription('## Title\n\nHello **world**\n\n- item')));
    expect(find.text('Title'), findsOneWidget);
    expect(find.text('Hello world'), findsOneWidget);
    expect(find.text('item'), findsOneWidget);
    expect(find.text('•'), findsOneWidget);
    expect(find.textContaining('**'), findsNothing);
  });

  testWidgets('long descriptions collapse with Show more / Show less', (tester) async {
    final long = List.generate(12, (i) => 'Paragraph number $i of a long write-up.').join('\n\n');
    await tester.pumpWidget(_wrap(CollapsibleDescription(long)));
    expect(find.text('Show more'), findsOneWidget);
    await tester.tap(find.text('Show more'));
    await tester.pumpAndSettle();
    expect(find.text('Show less'), findsOneWidget);
    expect(find.text('Paragraph number 11 of a long write-up.'), findsOneWidget);
  });

  testWidgets('short or empty descriptions show no toggle', (tester) async {
    await tester.pumpWidget(_wrap(const CollapsibleDescription('Short one.')));
    expect(find.text('Show more'), findsNothing);
    await tester.pumpWidget(_wrap(const CollapsibleDescription('')));
    expect(find.byType(Text), findsNothing);
  });
}
