import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/stock_entry.dart';
import '../../services/grower_inventory_service.dart';
import '../../widgets/sheet_widgets.dart';
import '../../widgets/stock_widgets.dart';
import 'add_stock_sheet.dart';
import 'stock_detail_page.dart';

/// Which lots the list shows.
enum StockFilter { inStock, listed, partlySold, soldOut }

extension on StockFilter {
  /// Label colour in the filter bar (readable on white and on grey).
  Color get textColor => switch (this) {
    StockFilter.inStock => StockColors.available,
    StockFilter.listed => const Color(0xFFB87512),
    StockFilter.partlySold => const Color(0xFF555955),
    StockFilter.soldOut => const Color(0xFF555955),
  };

  String get label => switch (this) {
    StockFilter.inStock => 'Available',
    StockFilter.listed => 'Listed',
    StockFilter.partlySold => 'Partly sold',
    StockFilter.soldOut => 'Sold out',
  };
}

class MyStockPage extends StatefulWidget {
  const MyStockPage({super.key});

  @override
  State<MyStockPage> createState() => _MyStockPageState();
}

class _MyStockPageState extends State<MyStockPage> {
  static const Color primaryGreen = Color(0xFF1F6B45);
  static const Color divider = Color(0xFFE5EAE6);
  static const Color mutedText = Color(0xFF5D6A61);
  static const Color soldText = Color(0xFF555955);
  static const Color listedText = Color(0xFFB87512);

  final inventory = GrowerInventoryService.instance;

  /// null shows every product type.
  String? productTypeFilter;
  StockFilter filter = StockFilter.inStock;

  Future<void> openAddStock() async {
    await showAddStockSheet(context);
    if (mounted) setState(() {});
  }

  Future<void> openStockDetails(StockEntry stock) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => StockDetailPage(stockId: stock.stockId),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    inventory.expireOverdue();
    final lots = inventory.stockEntries.map(_LotView.new).toList();
    final productTypes = _productTypeSummaries(lots);

    // Clear the product type filter if that product type has no stock left.
    if (productTypeFilter != null &&
        !productTypes.any((g) => g.productType == productTypeFilter)) {
      productTypeFilter = null;
    }

    final inProductType = lots
        .where(
          (lot) =>
              productTypeFilter == null ||
              lot.stock.productType == productTypeFilter,
        )
        .toList();
    final byFilter = {
      for (final f in StockFilter.values)
        f: inProductType.where((lot) => lot.matches(f)).toList(),
    };

    final visible = byFilter[filter]!
      ..sort((a, b) {
        if (filter == StockFilter.soldOut) {
          // Newest sales first.
          final aDate = a.lastSale ?? a.stock.productionDate;
          final bDate = b.lastSale ?? b.stock.productionDate;
          return bDate.compareTo(aDate);
        }
        // Oldest rubber first, so it gets sold first.
        return a.stock.productionDate.compareTo(b.stock.productionDate);
      });

    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: const Text('My Stock'),
        backgroundColor: SheetStyle.background,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: openAddStock,
        backgroundColor: primaryGreen,
        foregroundColor: Colors.white,
        shape: const StadiumBorder(),
        icon: const Icon(Icons.add),
        label: const Text(
          'Add Stock',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
        children: [
          _buildOverview(productTypes),
          if (productTypes.isNotEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 6, 4, 0),
              child: Text(
                'Tap a product type to see only its lots.',
                style: TextStyle(fontSize: 12, color: mutedText),
              ),
            ),
          const SizedBox(height: 12),
          _buildFilterChips(byFilter),
          const SizedBox(height: 8),
          if (visible.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                _summary(visible),
                style: const TextStyle(fontSize: 12, color: mutedText),
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (visible.isEmpty)
            _buildEmpty()
          else
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < visible.length; i++) ...[
                    if (i > 0) const Divider(height: 1, color: divider),
                    _buildLotRow(visible[i]),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Stock Overview

  /// Product types that still have rubber on hand, A–Z. "Partly sold" counts sales
  /// from those lots only; fully sold lots are left out.
  List<_ProductTypeSummary> _productTypeSummaries(List<_LotView> lots) {
    final byProductType = <String, _ProductTypeSummary>{};
    for (final lot in lots) {
      if (lot.isSoldOut) continue;
      final g = byProductType.putIfAbsent(
        lot.stock.productType,
        () => _ProductTypeSummary(lot.stock.productType),
      );
      g.available += lot.available;
      g.listed += lot.listed;
      g.sold += lot.stock.soldQuantity;
    }
    return byProductType.values.toList()
      ..sort((a, b) => a.productType.compareTo(b.productType));
  }

  static const double _cardSize = 150;
  static const double _cardGap = 10;

  Widget _buildOverview(List<_ProductTypeSummary> productTypes) {
    // Hint only when the cards don't all fit on screen.
    final width = MediaQuery.sizeOf(context).width - 32;
    final overflows =
        productTypes.length * (_cardSize + _cardGap) - _cardGap > width;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 0, 8),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Stock Overview',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
              ),
              if (productTypeFilter != null)
                TextButton(
                  onPressed: () => setState(() => productTypeFilter = null),
                  style: TextButton.styleFrom(
                    foregroundColor: primaryGreen,
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text(
                    'Show all',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                )
              else if (overflows)
                const Text(
                  'Swipe for more product types',
                  style: TextStyle(fontSize: 12, color: mutedText),
                ),
            ],
          ),
        ),
        if (productTypes.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Text(
              'No stock on hand. Tap Add Stock to record a lot.',
              style: TextStyle(fontSize: 13, color: mutedText),
            ),
          )
        else
          _ProductTypeCarousel(
            itemCount: productTypes.length,
            cardSize: _cardSize,
            gap: _cardGap,
            itemBuilder: (index) => _buildProductTypeCard(productTypes[index]),
          ),
      ],
    );
  }

  Widget _buildProductTypeCard(_ProductTypeSummary productType) {
    final selected = productTypeFilter == productType.productType;
    final faded = productTypeFilter != null && !selected;
    final onHand = productType.available + productType.listed;

    return Opacity(
      opacity: faded ? 0.5 : 1,
      child: Material(
        color: selected ? const Color(0xFFF3FAF5) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? primaryGreen : Colors.white,
            width: 1.5,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(
            () => productTypeFilter = selected ? null : productType.productType,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        productType.productType,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: selected ? primaryGreen : null,
                        ),
                      ),
                    ),
                    if (selected)
                      const Icon(Icons.check, size: 16, color: primaryGreen),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  formatKg(onHand),
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                StockBreakdownBar(
                  total:
                      productType.available +
                      productType.listed +
                      productType.sold,
                  sold: productType.sold,
                  listed: productType.listed,
                  showLegend: false,
                  height: 6,
                ),
                const Spacer(),
                _figure(
                  'Available',
                  productType.available,
                  StockColors.available,
                  primaryGreen,
                ),
                const SizedBox(height: 3),
                _figure(
                  'Listed',
                  productType.listed,
                  StockColors.listed,
                  listedText,
                ),
                const SizedBox(height: 3),
                _figure(
                  'Partly sold',
                  productType.sold,
                  StockColors.sold,
                  soldText,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// One "● Label ......... 123 kg" line inside a product type card.
  Widget _figure(String label, double kg, Color dot, Color valueColor) {
    return Row(
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: dot,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: mutedText),
          ),
        ),
        Text(
          formatKg(kg),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: valueColor,
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Filters

  /// Segmented bar like the Khata's All · Overdue · Due · Paid: a soft grey
  /// track, the chosen one on a white pill, each label in its own colour
  /// with its count underneath.
  Widget _buildFilterChips(Map<StockFilter, List<_LotView>> byFilter) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFE7EDE8),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (final f in StockFilter.values)
            Expanded(
              child: Semantics(
                selected: filter == f,
                button: true,
                child: Material(
                  key: ValueKey('stockFilter-${f.name}'),
                  color: filter == f ? Colors.white : Colors.transparent,
                  elevation: filter == f ? 1 : 0,
                  borderRadius: BorderRadius.circular(11),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(11),
                    onTap: () => setState(() => filter = f),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Column(
                        children: [
                          Text(
                            f.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: filter == f
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: f.textColor,
                            ),
                          ),
                          Text(
                            '${byFilter[f]!.length}',
                            style: TextStyle(fontSize: 11, color: f.textColor),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _summary(List<_LotView> lots) {
    double sum(double Function(_LotView) of) =>
        lots.fold(0, (total, lot) => total + of(lot));

    switch (filter) {
      case StockFilter.inStock:
        return '${formatKg(sum((l) => l.available))} ready to sell';
      case StockFilter.listed:
        return '${formatKg(sum((l) => l.listed))} waiting for buyers';
      case StockFilter.partlySold:
        return '${formatKg(sum((l) => l.stock.soldQuantity))} sold from lots '
            'that still have stock';
      case StockFilter.soldOut:
        final count = lots.length;
        return '${formatKg(sum((l) => l.stock.soldQuantity))} sold from '
            '$count ${count == 1 ? 'lot' : 'lots'}';
    }
  }

  Widget _buildEmpty() {
    final text = switch (filter) {
      StockFilter.inStock =>
        'Nothing available. Tap Add Stock to record a lot.',
      StockFilter.listed => 'No lots are listed for sale.',
      StockFilter.partlySold => 'No lots are partly sold.',
      StockFilter.soldOut => 'No lots have sold out yet.',
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          const Icon(Icons.inventory_2_outlined, size: 36, color: Colors.grey),
          const SizedBox(height: 10),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: mutedText),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Lot rows

  /// Lot number, date, and one kg figure for the selected filter.
  Widget _buildLotRow(_LotView lot) {
    final stock = lot.stock;
    final soldOut = filter == StockFilter.soldOut;

    final (String number, Color numberColor) = switch (filter) {
      StockFilter.inStock => (formatKg(lot.available), primaryGreen),
      StockFilter.listed => (formatKg(lot.listed), listedText),
      StockFilter.partlySold => (formatKg(stock.soldQuantity), soldText),
      StockFilter.soldOut => (formatKg(stock.soldQuantity), soldText),
    };

    final line = soldOut && lot.lastSale != null
        ? '${formatDate(stock.productionDate)} · '
              'Sold ${formatDate(lot.lastSale!)}'
        : formatDate(stock.productionDate);

    return InkWell(
      onTap: () => openStockDetails(stock),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 10, 13),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    stock.lotNumber,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: soldOut ? soldText : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    line,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: mutedText),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              number,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: numberColor,
              ),
            ),
            const SizedBox(width: 2),
            const Icon(Icons.chevron_right, size: 20, color: Color(0xFFA3ABA5)),
          ],
        ),
      ),
    );
  }
}

/// One lot with the figures the list needs, worked out once per build.
class _LotView {
  final StockEntry stock;
  final double listed;
  final double available;
  final StockStatus status;
  final int salesCount;
  final DateTime? lastSale;

  factory _LotView(StockEntry stock) {
    final inventory = GrowerInventoryService.instance;
    final listed = inventory.listedQuantityForStock(stock.stockId);
    return _LotView._(
      stock: stock,
      listed: listed,
      available: inventory.availableQuantityForStock(stock.stockId),
      status: StockStatus.of(stock, listed),
      salesCount: inventory.salesForStock(stock.stockId).length,
      lastSale: inventory.lastSaleDate(stock.stockId),
    );
  }

  const _LotView._({
    required this.stock,
    required this.listed,
    required this.available,
    required this.status,
    required this.salesCount,
    required this.lastSale,
  });

  static const double _epsilon = 0.000001;

  bool get isSoldOut => stock.remainingQuantity <= _epsilon;

  /// A lot can match several filters, e.g. partly listed and partly sold.
  bool matches(StockFilter filter) => switch (filter) {
    StockFilter.inStock => available > _epsilon,
    StockFilter.listed => listed > _epsilon && !isSoldOut,
    StockFilter.partlySold => stock.soldQuantity > _epsilon && !isSoldOut,
    StockFilter.soldOut => isSoldOut,
  };
}

/// Running totals for one product type in the overview.
class _ProductTypeSummary {
  final String productType;
  double available = 0;
  double listed = 0;
  double sold = 0;

  _ProductTypeSummary(this.productType);
}

/// Sideways-swipeable row of square cards with page dots underneath.
class _ProductTypeCarousel extends StatefulWidget {
  final int itemCount;
  final double cardSize;
  final double gap;
  final Widget Function(int index) itemBuilder;

  const _ProductTypeCarousel({
    required this.itemCount,
    required this.cardSize,
    required this.gap,
    required this.itemBuilder,
  });

  @override
  State<_ProductTypeCarousel> createState() => _ProductTypeCarouselState();
}

class _ProductTypeCarouselState extends State<_ProductTypeCarousel> {
  final _controller = ScrollController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = constraints.maxWidth;
        final content =
            widget.itemCount * (widget.cardSize + widget.gap) - widget.gap;
        final pages = content <= viewport ? 1 : (content / viewport).ceil();

        var active = 0;
        if (pages > 1 && _controller.hasClients) {
          final max = _controller.position.maxScrollExtent;
          if (max > 0) {
            active = (_controller.offset / max * (pages - 1)).round();
          }
        }

        return Column(
          children: [
            SizedBox(
              height: widget.cardSize,
              child: ListView.separated(
                controller: _controller,
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                itemCount: widget.itemCount,
                separatorBuilder: (_, _) => SizedBox(width: widget.gap),
                itemBuilder: (context, index) => SizedBox(
                  width: widget.cardSize,
                  child: widget.itemBuilder(index),
                ),
              ),
            ),
            if (pages > 1) ...[
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < pages; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == active ? 16 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i == active
                            ? SheetStyle.primary
                            : const Color(0xFFC9D3CC),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}
