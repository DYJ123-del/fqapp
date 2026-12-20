import 'dart:async';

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

  final entries = [
    legadoEntry(sourceUrl: 'https://a.test', sourceName: '来源A', name: '测试之书'),
    legadoEntry(sourceUrl: 'https://b.test', sourceName: '来源B', name: '测试之书'),
    legadoEntry(
      sourceUrl: 'https://a.test',
      sourceName: '来源A',
      name: '另一本书',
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

  testWidgets('默认搜索并行搜全部书源：分组卡片带来源标签', (tester) async {
    var bookSourceCalls = 0;
    await tester.pumpWidget(
      AppUiHost(
        store: AppThemeStyleStore()..value = AppThemeStyle.classic,
        home: SearchPage(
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
    await search(tester, '测试之书');

    expect(bookSourceCalls, 1);
    expect(find.text('番茄结果'), findsOneWidget);
    expect(find.text('书源搜索结果'), findsOneWidget);
    // 同书名同作者的两条 legado 结果聚成一组：entries[0]（来源A）与
    // entries[1]（来源B）的标签必须在同一张分组卡里；另一组（另一本书）
    // 折进区块头统计（2 本）。
    final firstChip = find.byKey(
      ValueKey(('book-source-chip', entries[0].identityKey)),
    );
    final firstCard = find.ancestor(of: firstChip, matching: find.byType(Card));
    expect(firstCard, findsOneWidget);
    expect(
      find.descendant(of: firstCard, matching: find.text('来源B')),
      findsOneWidget,
    );
    expect(find.text('2 个来源 · 2 本'), findsOneWidget);
  });

  testWidgets('档案风格也在书尾展示书源结果区块', (tester) async {
    await tester.pumpWidget(
      AppUiHost(
        store: AppThemeStyleStore()..value = AppThemeStyle.archive,
        home: SearchPage(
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
    expect(find.text('书源搜索结果'), findsOneWidget);
    expect(find.text('来源A'), findsOneWidget);
    expect(find.text('来源B'), findsOneWidget);
  });

  testWidgets('番茄无结果而书源有结果时不再只显示空态', (tester) async {
    await tester.pumpWidget(
      AppUiHost(
        store: AppThemeStyleStore()..value = AppThemeStyle.classic,
        home: SearchPage(
          searchLoader: (query, {required int tabType, required int offset}) async =>
              [SearchTab(title: '综合', items: const [], hasMore: false)],
          bookSourceSearchLoader: (query, {cancellation}) async =>
              AggregatedNovelSearchResponse(
                entries: entries.take(1).toList(),
                failures: const [],
              ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await search(tester, '测试之书');

    expect(find.text('书源搜索结果'), findsOneWidget);
    expect(find.text('来源A'), findsOneWidget);
    expect(find.text('没有找到相关故事'), findsNothing);
  });

  testWidgets('书旗页签不掺书源区块', (tester) async {
    var bookSourceCalls = 0;
    await tester.pumpWidget(
      AppUiHost(
        store: AppThemeStyleStore()..value = AppThemeStyle.classic,
        home: SearchPage(
          searchLoader: loader('番茄结果'),
          shuqiSearchLoader: (query) async => {},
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
    await search(tester, '测试之书');
    expect(bookSourceCalls, 1);
    expect(find.text('书源搜索结果'), findsOneWidget);

    // 切到书旗页签重搜：不触发书源聚合，也不显示书源区块。
    await tester.tap(find.text('书旗'));
    await tester.pumpAndSettle();
    await search(tester, '测试之书');
    expect(bookSourceCalls, 1, reason: '书旗页签的搜索不应触发书源聚合');
    expect(find.text('书源搜索结果'), findsNothing);
  });

  testWidgets('官方搜索首屏失败时不吞书源结果', (tester) async {
    await tester.pumpWidget(
      AppUiHost(
        store: AppThemeStyleStore()..value = AppThemeStyle.classic,
        home: SearchPage(
          searchLoader:
              (query, {required int tabType, required int offset}) async =>
                  throw const FormatException('官方接口不可用'),
          bookSourceSearchLoader: (query, {cancellation}) async =>
              AggregatedNovelSearchResponse(
                entries: entries.take(1).toList(),
                failures: const [],
              ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await search(tester, '测试之书');

    // 错误态不能提前返回吞掉已成功的书源结果：区块照常展示。
    expect(find.text('书源搜索结果'), findsOneWidget);
    expect(find.text('来源A'), findsOneWidget);
  });

  testWidgets('换词重搜顶替旧书源结果，旧请求收到取消', (tester) async {
    final pending = <String, Completer<AggregatedNovelSearchResponse>>{};
    final cancellations = <AggregatedNovelSearchCancellation?>[];
    await tester.pumpWidget(
      AppUiHost(
        store: AppThemeStyleStore()..value = AppThemeStyle.classic,
        home: SearchPage(
          searchLoader: loader('番茄结果'),
          bookSourceSearchLoader: (query, {cancellation}) {
            cancellations.add(cancellation);
            return (pending[query] ??= Completer()).future;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 第一次搜索：书源聚合挂起（用固定时长 pump，避开 spinner 的
    // pumpAndSettle 超时）。
    await tester.enterText(find.byType(TextField), '第一本书');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // 第二次搜索：应取消第一次的在途聚合。
    await tester.enterText(find.byType(TextField), '第二本书');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(cancellations.length, 2);
    expect(
      cancellations.first!.isCancelled,
      isTrue,
      reason: '第二次搜索应取消第一次的在途聚合',
    );

    // 旧查询晚到落位：被代次守卫丢弃，不得渲染。此时新查询的聚合仍在
    // 挂起（spinner 常驻），只能固定时长 pump，不能 pumpAndSettle。
    pending['第一本书']!.complete(
      AggregatedNovelSearchResponse(
        entries: [
          legadoEntry(
            sourceUrl: 'https://old.test',
            sourceName: '旧来源',
            name: '第一本书',
            author: '旧作者',
          ),
        ],
        failures: const [],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('旧来源'), findsNothing);

    // 新查询落位后渲染新分组。
    pending['第二本书']!.complete(
      AggregatedNovelSearchResponse(
        entries: [
          legadoEntry(
            sourceUrl: 'https://new.test',
            sourceName: '新来源',
            name: '第二本书',
            author: '新作者',
          ),
        ],
        failures: const [],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('新来源'), findsOneWidget);
    expect(find.text('旧来源'), findsNothing);
  });

  testWidgets('ID 直查不触发书源聚合', (tester) async {
    var bookSourceCalls = 0;
    await tester.pumpWidget(
      AppUiHost(
        store: AppThemeStyleStore()..value = AppThemeStyle.classic,
        home: SearchPage(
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
}
