import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fqapp/models/legado_book_source.dart';
import 'package:fqapp/models/media_item.dart';
import 'package:fqapp/pages/search_page.dart';
import 'package:fqapp/services/aggregated_novel_search.dart';
import 'package:fqapp/services/app_theme_style.dart';
import 'package:fqapp/services/legado_book_service.dart';

import 'support/app_ui_host.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'search_list_view': false});
    return () {};
  });

  AggregatedNovelSearchEntry legadoEntry({
    required String sourceUrl,
    required String sourceName,
    required String name,
    String author = '测试作者',
    String bookUrl = 'https://example.test/book/1',
  }) => AggregatedNovelSearchEntry.fromLegado(
    source: LegadoBookSource(bookSourceUrl: sourceUrl, bookSourceName: sourceName),
    book: LegadoBookItem(
      sourceUrl: sourceUrl,
      sourceName: sourceName,
      bookUrl: bookUrl,
      name: name,
      author: author,
    ),
  );

  // 「测试之书」与查询精确同名 → rank 0；其余按作者/普通匹配排后。
  final entries = [
    legadoEntry(sourceUrl: 'https://a.test', sourceName: '来源A', name: '别的书'),
    legadoEntry(
      sourceUrl: 'https://b.test',
      sourceName: '来源B',
      name: '测试之书',
      author: '测试作者',
    ),
    legadoEntry(
      sourceUrl: 'https://a.test',
      sourceName: '来源A',
      name: '测试之书',
      author: '另一作者',
      bookUrl: 'https://example.test/book/2',
    ),
  ];

  MediaItem item(String id, String title) => MediaItem(
    id: id,
    title: title,
    cover: '',
    author: '',
    badge: '',
    ep: '',
    kind: 'book',
  );

  SearchPageLoader loader(String title) =>
      (query, {required int tabType, required int offset}) async => [
        SearchTab(title: '综合', items: [item('n1', title)], hasMore: false),
      ];

  Future<void> search(WidgetTester tester, String query) async {
    await tester.enterText(find.byType(TextField), query);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
  }

  Widget host({required AppThemeStyle style, required SearchPage page}) =>
      AppUiHost(store: AppThemeStyleStore()..value = style, home: page);

  testWidgets('聚合页签搜索全部书源，最符合的排最前', (tester) async {
    var bookSourceCalls = 0;
    await tester.pumpWidget(
      host(
        style: AppThemeStyle.classic,
        page: SearchPage(
          searchLoader: loader('番茄结果'),
          bookSourceSearchLoader: (query, {cancellation}) async {
            bookSourceCalls++;
            return AggregatedNovelSearchResponse(
              entries: entries,
              failures: const [],
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 切到「聚合」页签。
    await tester.tap(find.byKey(const Key('search-source-aggregate')));
    await tester.pumpAndSettle();

    await search(tester, '测试之书');

    expect(bookSourceCalls, 1);
    // 官方结果不出现在聚合页签。
    expect(find.text('番茄结果'), findsNothing);
    // 书名精确匹配的两个组（同名不同作者各成一组）排前，「别的书」排最后。
    final allCards = find.byType(Card);
    expect(allCards, findsNWidgets(3));
    final exactChip = find.byKey(
      ValueKey(('book-source-chip', entries[1].identityKey)),
    );
    final exactCard = find.ancestor(
      of: exactChip,
      matching: find.byType(Card),
    );
    expect(exactCard, findsOneWidget);
    // 精确匹配组是第一张卡。
    expect(exactCard.evaluate().first, allCards.evaluate().first);
    // 非精确组「别的书」排最后一张卡。
    final looseCard = find.ancestor(
      of: find.text('别的书'),
      matching: find.byType(Card),
    );
    expect(looseCard.evaluate().first, allCards.evaluate().last);
    expect(find.text('2 个来源 · 3 本'), findsOneWidget);
  });

  testWidgets('默认番茄搜索不触发书源聚合', (tester) async {
    var bookSourceCalls = 0;
    await tester.pumpWidget(
      host(
        style: AppThemeStyle.classic,
        page: SearchPage(
          searchLoader: loader('番茄结果'),
          bookSourceSearchLoader: (query, {cancellation}) async {
            bookSourceCalls++;
            return const AggregatedNovelSearchResponse(
              entries: [],
              failures: [],
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await search(tester, '测试之书');

    expect(bookSourceCalls, 0, reason: '番茄页签是纯官方搜索');
    expect(find.text('番茄结果'), findsOneWidget);
    expect(find.text('书源搜索结果'), findsNothing);
  });

  testWidgets('书旗页签不触发书源聚合', (tester) async {
    var bookSourceCalls = 0;
    await tester.pumpWidget(
      host(
        style: AppThemeStyle.classic,
        page: SearchPage(
          searchLoader: loader('番茄结果'),
          shuqiSearchLoader: (query) async => {},
          bookSourceSearchLoader: (query, {cancellation}) async {
            bookSourceCalls++;
            return const AggregatedNovelSearchResponse(
              entries: [],
              failures: [],
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await search(tester, '测试之书');
    expect(bookSourceCalls, 0);

    await tester.tap(find.byKey(const Key('search-shuqi-source')));
    await tester.pumpAndSettle();
    await search(tester, '测试之书');
    expect(bookSourceCalls, 0, reason: '书旗页签的搜索不应触发书源聚合');
    expect(find.text('书源搜索结果'), findsNothing);
  });

  testWidgets('档案风格聚合页签也能出结果', (tester) async {
    await tester.pumpWidget(
      host(
        style: AppThemeStyle.archive,
        page: SearchPage(
          searchLoader: loader('档案作品'),
          bookSourceSearchLoader: (query, {cancellation}) async =>
              AggregatedNovelSearchResponse(
                entries: entries.take(2).toList(),
                failures: const [],
              ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await search(tester, '测试之书');
    expect(find.text('档案作品'), findsOneWidget);

    // 档案分段页签切聚合。
    await tester.tap(find.text('聚合'));
    await tester.pumpAndSettle();
    await search(tester, '测试之书');

    expect(find.text('书源搜索结果'), findsOneWidget);
    expect(find.text('来源A'), findsOneWidget);
    expect(find.text('来源B'), findsOneWidget);
  });

  testWidgets('ID 直查不触发书源聚合', (tester) async {
    var bookSourceCalls = 0;
    await tester.pumpWidget(
      host(
        style: AppThemeStyle.classic,
        page: SearchPage(
          initialQuery: 'ID: 1984',
          idSearchLoader: (id) async => null,
          searchLoader: loader('番茄结果'),
          bookSourceSearchLoader: (query, {cancellation}) async {
            bookSourceCalls++;
            return const AggregatedNovelSearchResponse(
              entries: [],
              failures: [],
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(bookSourceCalls, 0, reason: 'ID 直查是限定搜索，不应触发书源聚合');
    expect(find.text('书源搜索结果'), findsNothing);
  });

  testWidgets('番茄分类页签在多跳来源切换后保持记忆', (tester) async {
    final tabTypes = <int>[];
    await tester.pumpWidget(
      host(
        style: AppThemeStyle.classic,
        page: SearchPage(
          searchLoader: (query, {required int tabType, required int offset}) async {
            tabTypes.add(tabType);
            return [SearchTab(title: '综合', items: [item('n1', '番茄结果')], hasMore: false)];
          },
          bookSourceSearchLoader: (query, {cancellation}) async =>
              const AggregatedNovelSearchResponse(entries: [], failures: []),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 先搜一次（综合 tabType=1），再切到「小说」分类触发请求（tabType=3）。
    await tester.enterText(find.byType(TextField), '第一个词');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(tabTypes.last, 1);

    await tester.tap(find.text('小说'));
    await tester.pumpAndSettle();
    expect(tabTypes.last, 3, reason: '「小说」分类 tabType=3');

    await tester.tap(find.byKey(const Key('search-source-aggregate')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('search-shuqi-source')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('search-source-fanqie')));
    await tester.pumpAndSettle();

    // 切回番茄后不重新发请求（分类已有结果）；清输入重新搜，请求应仍是
    // 「小说」的 tabType=3，而不是被洗回综合=1。
    await tester.enterText(find.byType(TextField), '另一个词');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(tabTypes.last, 3, reason: '多跳来源切换后番茄分类记忆应保持（小说=3）');
  });
}
