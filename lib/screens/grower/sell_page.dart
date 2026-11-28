import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/sell_listing.dart';
import '../../services/grower_inventory_service.dart';
import '../../services/market_rates.dart';
import '../../widgets/sheet_widgets.dart';
import 'listing_detail_sheet.dart';
import 'post_listing_sheet.dart';
import 'record_sale_sheet.dart';

enum SellFilter { active, sold, expired, cancelled }

extension on SellFilter {
  String get label => switch (this) {
    SellFilter.active => 'Active',
    SellFilter.sold => 'Sold',
    SellFilter.expired => 'Expired',
    SellFilter.cancelled => 'Cancelled',
  };

  /// Label colour in the filter bar (readable on white and on grey).
  Color get color => switch (this) {
    SellFilter.active => const Color(0xFFB87512),
    SellFilter.sold => const Color(0xFF555955),
    SellFilter.expired => const Color(0xFF6B7C93),
    SellFilter.cancelled => const Color(0xFFB5473A),
  };

  bool matches(SellListing listing) => switch (this) {
    SellFilter.active => listing.status == ListingStatus.active,
    SellFilter.sold => listing.status == ListingStatus.completed,
    SellFilter.expired => listing.status == ListingStatus.expired,
    SellFilter.cancelled => listing.status == ListingStatus.cancelled,
  };
}

class SellPage extends StatefulWidget {
  const SellPage({super.key});

  @override
  State<SellPage> createState() => _SellPageState();
}

class _SellPageState extends State<SellPage> {
  static const Color primaryGreen = Color(0xFF1F6B45);
  static const Color listedText = Color(0xFFB87512);
  static const Color mutedText = Color(0xFF5D6A61);
  static const Color greyText = Color(0xFF555955);
  static const Color divider = Color(0xFFE5EAE6);

  final inventory = GrowerInventoryService.instance;

  SellFilter filter = SellFilter.active;
  String? productTypeFilter;

  Future<void> _postListing() async {
    final posted = await showPostListingSheet(context);
    if (!mounted) return;
    setState(() {
      if (posted != null) {
        filter = SellFilter.active;
        productTypeFilter = null;
      }
    });
  }

  Future<void> _openListing(SellListing listing) async {
    final action = await showListingDetailSheet(context, listing.listingId);
    if (!mounted) return;
    if (action == ListingAction.markSold) {
      final sale = await showRecordSaleSheet(
        context,
        listingId: listing.listingId,
      );
      if (!mounted) return;
      if (sale != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${listing.displayId} sold to ${sale.buyer} · ${formatRupees(sale.net)}',
            ),
          ),
        );
      }
    }
    if (action == ListingAction.relist) {
      final posted = await showPostListingSheet(context, relist: listing);
      if (!mounted) return;
      if (posted != null) {
        filter = SellFilter.active;
        productTypeFilter = null;
      }
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    inventory.expireOverdue();
    final listings = inventory.listings;
    final productTypes = _productTypeSummaries(listings);

    if (productTypeFilter != null &&
        !productTypes.any((g) => g.productType == productTypeFilter)) {
      productTypeFilter = null;
    }

    final inProductType = listings
        .where(
          (l) =>
              productTypeFilter == null || l.productType == productTypeFilter,
        )
        .toList();
    final byFilter = {
      for (final f in SellFilter.values)
        f: inProductType.where(f.matches).toList(),
    };
    final visible = byFilter[filter]!
      ..sort((a, b) {
        if (filter == SellFilter.active) {
          return a.listedAt.compareTo(b.listedAt);
        }
        return _closedAt(b).compareTo(_closedAt(a));
      });

    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        title: const Text('My Listings'),
        backgroundColor: SheetStyle.background,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _postListing,
        backgroundColor: primaryGreen,
        foregroundColor: Colors.white,
        shape: const StadiumBorder(),
        icon: const Icon(Icons.add),
        label: const Text(
          'Post Listing',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(top: 4, bottom: 100),
        children: [
          _buildOverview(productTypes),
          const SizedBox(height: 14),
          _buildFilterChips(byFilter),
          const SizedBox(height: 8),
          if (visible.isEmpty)
            _buildEmpty()
          else ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                _summary(visible),
                style: const TextStyle(fontSize: 12, color: mutedText),
              ),
            ),
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < visible.length; i++) ...[
                    if (i > 0) const Divider(height: 1, color: divider),
                    _buildRow(visible[i]),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  DateTime _closedAt(SellListing l) =>
      l.completedAt ??
      l.cancelledAt ??
      (l.status == ListingStatus.expired ? l.terms?.availableUntil : null) ??
      l.listedAt;

  // ---------------------------------------------------------------------------
  // Listing Overview (active listings per product type)

  List<_ProductTypeListing> _productTypeSummaries(List<SellListing> listings) {
    final byProductType = <String, _ProductTypeListing>{};
    for (final l in listings.where(SellFilter.active.matches)) {
      final g = byProductType.putIfAbsent(
        l.productType,
        () => _ProductTypeListing(l.productType),
      );
      g.kg += l.listedQuantity;
      g.value += l.value;
    }
    return byProductType.values.toList()
      ..sort((a, b) => a.productType.compareTo(b.productType));
  }

  Widget _buildOverview(List<_ProductTypeListing> productTypes) {
    final width = MediaQuery.sizeOf(context).width - 32;
    final overflows = productTypes.length * 150 - 10 > width;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 16, 8),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Listing Overview',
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
            margin: const EdgeInsets.symmetric(horizontal: 16),
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Text(
              'No active listings. Tap Post Listing to sell.',
              style: TextStyle(fontSize: 13, color: mutedText),
            ),
          )
        else ...[
          SizedBox(
            height: 126,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: productTypes.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) => _buildProductTypeCard(productTypes[i]),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Text(
              'Tap a product type to see only its listings.',
              style: TextStyle(fontSize: 12, color: mutedText),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildProductTypeCard(_ProductTypeListing g) {
    final selected = productTypeFilter == g.productType;
    final market = MarketRates.rateFor(g.productType);

    Widget figure(String label, String value) => Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 11, color: mutedText),
          ),
        ),
        Text(
          value,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ],
    );

    return Opacity(
      opacity: productTypeFilter != null && !selected ? 0.5 : 1,
      child: SizedBox(
        width: 140,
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
              () => productTypeFilter = selected ? null : g.productType,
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
                          g.productType,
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
                  Text(
                    formatKg(g.kg),
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                      color: listedText,
                    ),
                  ),
                  const Spacer(),
                  figure('Avg price', '₹${(g.value / g.kg).round()}'),
                  const SizedBox(height: 3),
                  figure('Market', market == null ? '—' : '₹${market.round()}'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Filters and rows

  /// Segmented bar like the Khata's All · Overdue · Due · Paid: a soft grey
  /// track, the chosen one on a white pill, each label in its own colour
  /// with its count underneath.
  Widget _buildFilterChips(Map<SellFilter, List<SellListing>> byFilter) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: const Color(0xFFE7EDE8),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            for (final f in SellFilter.values)
              Expanded(
                child: Semantics(
                  selected: filter == f,
                  button: true,
                  child: Material(
                    key: ValueKey('sellFilter-${f.name}'),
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
                                color: f.color,
                              ),
                            ),
                            Text(
                              '${byFilter[f]!.length}',
                              style: TextStyle(fontSize: 11, color: f.color),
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
      ),
    );
  }

  String _summary(List<SellListing> listings) {
    final kg = listings.fold<double>(0, (t, l) => t + l.listedQuantity);
    return switch (filter) {
      SellFilter.active => '${formatKg(kg)} waiting for buyers',
      SellFilter.sold => '${formatKg(kg)} sold',
      SellFilter.expired => '${formatKg(kg)} back in stock',
      SellFilter.cancelled => '${formatKg(kg)} withdrawn',
    };
  }

  Widget _buildEmpty() {
    final text = switch (filter) {
      SellFilter.active => 'No active listings. Tap Post Listing to sell.',
      SellFilter.sold => 'Nothing sold yet.',
      SellFilter.expired => 'No expired listings.',
      SellFilter.cancelled => 'No cancelled listings.',
    };
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13, color: mutedText),
      ),
    );
  }

  Widget _buildRow(SellListing listing) {
    final active = listing.status == ListingStatus.active;
    final cancelled = listing.status == ListingStatus.cancelled;

    final line = switch (listing.status) {
      ListingStatus.active => formatDate(listing.listedAt),
      ListingStatus.completed => 'Sold ${formatDate(_closedAt(listing))}',
      ListingStatus.expired => 'Expired ${formatDate(_closedAt(listing))}',
      ListingStatus.cancelled => 'Cancelled ${formatDate(_closedAt(listing))}',
    };

    return InkWell(
      onTap: () => _openListing(listing),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 10, 13),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    listing.displayId,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: active ? null : greyText,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    line,
                    style: const TextStyle(fontSize: 12, color: mutedText),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatKg(listing.listedQuantity),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: active ? listedText : greyText,
                    decoration: cancelled ? TextDecoration.lineThrough : null,
                  ),
                ),
                Text(
                  '₹${_price(listing.askingPrice)}/kg',
                  style: const TextStyle(fontSize: 11, color: mutedText),
                ),
              ],
            ),
            const SizedBox(width: 2),
            const Icon(Icons.chevron_right, size: 20, color: Color(0xFFA3ABA5)),
          ],
        ),
      ),
    );
  }

  String _price(double price) => price == price.roundToDouble()
      ? price.toStringAsFixed(0)
      : price.toStringAsFixed(2);
}

/// Active listings of one product type, for the overview cards.
class _ProductTypeListing {
  final String productType;
  double kg = 0;
  double value = 0;

  _ProductTypeListing(this.productType);
}
