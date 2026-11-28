import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/sell_listing.dart';
import '../../models/stock_entry.dart';
import '../../services/grower_inventory_service.dart';
import '../../widgets/sheet_widgets.dart';
import '../../widgets/stock_widgets.dart';
import 'add_stock_sheet.dart';
import 'adjust_quantity_sheet.dart';
import 'post_listing_sheet.dart';

class StockDetailPage extends StatefulWidget {
  final String stockId;

  const StockDetailPage({super.key, required this.stockId});

  @override
  State<StockDetailPage> createState() => _StockDetailPageState();
}

class _StockDetailPageState extends State<StockDetailPage> {
  static const Color primaryGreen = Color(0xFF1F6B45);
  static const Color borderColor = Color(0xFFE5EAE6);

  final inventory = GrowerInventoryService.instance;

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _edit(StockEntry stock) async {
    await showAddStockSheet(context, stock: stock);
    if (mounted) setState(() {});
  }

  Future<void> _delete(StockEntry stock) async {
    if (inventory.isStockCommitted(stock.stockId)) {
      _showMessage(
        'This lot can\'t be deleted because part of it is listed or sold.',
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${stock.lotNumber}?'),
        content: Text(
          '${stock.productType}, ${formatKg(stock.currentQuantity)} will be '
          'removed from your stock. This can\'t be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      inventory.deleteStockEntry(stock.stockId);
    } on StateError catch (error) {
      _showMessage(error.message);
      return;
    }

    _showMessage('${stock.lotNumber} deleted');
    Navigator.pop(context, true);
  }

  Future<void> _adjust(StockEntry stock) async {
    // The sheet saves the adjustment and shows its own errors.
    final saved = await showAdjustQuantitySheet(context, stock);
    if (saved && mounted) setState(() {});
  }

  Future<void> _sell(StockEntry stock) async {
    if (inventory.availableQuantityForStock(stock.stockId) <= 0) {
      _showMessage('Nothing left to sell in this lot.');
      return;
    }

    // Same form as Post Listing, starting at step 3 with this lot.
    await showPostListingSheet(context, lotId: stock.stockId);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    inventory.expireOverdue();
    final stock = inventory.stockById(widget.stockId);

    if (stock == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This lot no longer exists.')),
      );
    }

    final listed = inventory.listedQuantityForStock(stock.stockId);
    final status = StockStatus.of(stock, listed);
    final soldOut = status == StockStatus.soldOut;
    final uses = inventory.listingsForStock(stock.stockId);

    return Scaffold(
      backgroundColor: SheetStyle.background,
      appBar: AppBar(
        backgroundColor: SheetStyle.background,
        title: Text(stock.lotNumber),
        // A sold-out lot is a closed record: no edit, delete or adjust.
        actions: soldOut
            ? null
            : [
                IconButton(
                  tooltip: 'Edit',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _edit(stock),
                ),
                IconButton(
                  tooltip: 'Delete',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _delete(stock),
                ),
              ],
      ),
      bottomNavigationBar: soldOut
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _adjust(stock),
                        icon: const Icon(Icons.tune),
                        label: const Text('Adjust Qty'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                          shape: const StadiumBorder(),
                          foregroundColor: primaryGreen,
                          backgroundColor: Colors.white,
                          side: const BorderSide(
                            color: Color(0xFF9DB5A5),
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => _sell(stock),
                        icon: const Icon(Icons.sell_outlined),
                        label: const Text('Sell This Lot'),
                        style: FilledButton.styleFrom(
                          backgroundColor: primaryGreen,
                          minimumSize: const Size.fromHeight(50),
                          shape: const StadiumBorder(),
                          elevation: 3,
                          shadowColor: primaryGreen.withValues(alpha: 0.45),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Details
          _section(
            title: 'Details',
            children: [
              _row('Product Type', stock.productType),
              _row('Recorded quantity', formatKg(stock.quantity)),
              if (stock.adjustments.isNotEmpty)
                _row('After adjustments', formatKg(stock.currentQuantity)),
              _row('Created on', formatDate(stock.productionDate)),
              _row('Source', stock.source.label, last: stock.remarks == null),
              if (stock.remarks != null)
                _row('Remarks', stock.remarks!, last: true),
            ],
          ),

          const SizedBox(height: 16),

          // Where it went
          _section(
            title: 'Where It Went',
            children: uses.isEmpty
                ? [
                    const Text(
                      'Not listed for sale yet.',
                      style: TextStyle(color: Colors.grey),
                    ),
                  ]
                : [
                    for (var i = 0; i < uses.length; i++)
                      _row(
                        '${uses[i].listing.displayId} · '
                        '${_listingStatusLabel(uses[i].listing.status)}'
                        '  ·  ${formatDate(_listingDate(uses[i].listing))}',
                        formatKg(uses[i].quantity),
                        last: i == uses.length - 1,
                      ),
                  ],
          ),

          const SizedBox(height: 16),

          // Adjustments
          _section(
            title: 'Adjustments',
            children: [
              if (stock.adjustments.isEmpty)
                const Text(
                  'No weight changes recorded.',
                  style: TextStyle(color: Colors.grey),
                ),
              for (var i = stock.adjustments.length - 1; i >= 0; i--)
                _row(
                  '${stock.adjustments[i].reason}'
                      '  ·  ${formatDate(stock.adjustments[i].date)}',
                  '${stock.adjustments[i].amount > 0 ? '+' : '−'}'
                      '${formatKg(stock.adjustments[i].amount.abs())}',
                  last: i == 0,
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// A sale shows when it completed; anything else when it was listed.
  DateTime _listingDate(SellListing listing) =>
      listing.status == ListingStatus.completed
      ? (listing.completedAt ?? listing.listedAt)
      : listing.listedAt;

  String _listingStatusLabel(ListingStatus status) {
    switch (status) {
      case ListingStatus.active:
        return 'Listed';
      case ListingStatus.completed:
        return 'Sold';
      case ListingStatus.cancelled:
        return 'Cancelled';
      case ListingStatus.expired:
        return 'Expired';
    }
  }

  Widget _section({String? title, required List<Widget> children}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Text(
              title,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
          ],
          ...children,
        ],
      ),
    );
  }

  Widget _row(
    String label,
    String value, {
    Color? valueColor,
    bool last = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: borderColor)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: Colors.black54, fontSize: 14),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: valueColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
