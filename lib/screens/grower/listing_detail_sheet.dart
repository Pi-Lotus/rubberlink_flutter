import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../models/sell_listing.dart';
import '../../services/grower_inventory_service.dart';
import '../../services/market_rates.dart';
import '../../widgets/sheet_widgets.dart';

/// What the grower did in the details sheet.
/// [markSold]: the caller opens the Mark as sold sheet (buyer, kg, payment).
enum ListingAction { changed, relist, markSold }

/// Shows a listing's details. Active listings can be marked as sold or
/// cancelled; expired ones can be relisted. Returns [ListingAction.changed]
/// when the listing changed, [ListingAction.relist] when the grower wants to
/// post it again (the caller opens Post Listing), or null.
Future<ListingAction?> showListingDetailSheet(
  BuildContext context,
  String listingId,
) {
  return showRubberSheet<ListingAction>(
    context,
    ListingDetailSheet(listingId: listingId),
  );
}

class ListingDetailSheet extends StatefulWidget {
  final String listingId;

  const ListingDetailSheet({super.key, required this.listingId});

  @override
  State<ListingDetailSheet> createState() => _ListingDetailSheetState();
}

class _ListingDetailSheetState extends State<ListingDetailSheet> {
  final inventory = GrowerInventoryService.instance;
  String? error;

  Future<void> _close(SellListing listing, {required bool sold}) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          sold
              ? 'Mark ${listing.displayId} as sold?'
              : 'Cancel ${listing.displayId}?',
        ),
        content: Text(
          sold
              ? '${formatKg(listing.listedQuantity)} will move from listed to '
                    'sold in its lots. This can\'t be undone.'
              : '${formatKg(listing.listedQuantity)} will go back to '
                    'available in its lots.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(sold ? 'Not yet' : 'Keep listing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(sold ? 'Mark as sold' : 'Cancel listing'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      if (sold) {
        inventory.completeListing(listing.listingId);
      } else {
        inventory.cancelListing(listing.listingId);
      }
    } on StateError catch (e) {
      setState(() => error = e.message);
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context, ListingAction.changed);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          sold
              ? '${listing.displayId} marked as sold'
              : '${listing.displayId} cancelled',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final listing = inventory.listingById(widget.listingId);
    if (listing == null) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('This listing no longer exists.'),
      );
    }

    final active = listing.status == ListingStatus.active;
    final expired = listing.status == ListingStatus.expired;
    final market = MarketRates.rateFor(listing.productType);
    final terms = listing.terms;

    final status = switch (listing.status) {
      ListingStatus.active =>
        'Listed ${formatDate(listing.listedAt)} · waiting for a buyer',
      ListingStatus.completed =>
        'Sold ${formatDate(listing.completedAt ?? listing.listedAt)}',
      ListingStatus.expired =>
        'Expired ${formatDate(terms?.availableUntil ?? listing.listedAt)}'
            ' · ${formatKg(listing.listedQuantity)} back in stock',
      ListingStatus.cancelled =>
        'Cancelled ${formatDate(listing.cancelledAt ?? listing.listedAt)}',
    };

    return SheetLayout(
      title: listing.displayId,
      subtitle: status,
      error: error,
      buttonLabel: active
          ? 'Mark as sold'
          : expired
          ? 'Relist'
          : null,
      onSave: active
          ? () => Navigator.pop(context, ListingAction.markSold)
          : expired
          ? () => Navigator.pop(context, ListingAction.relist)
          : null,
      secondaryLabel: active
          ? 'Cancel listing'
          : expired
          ? 'Close'
          : null,
      onSecondary: active
          ? () => _close(listing, sold: false)
          : expired
          ? () => Navigator.pop(context)
          : null,
      children: [
        const SizedBox(height: 12),
        _card([
          ('Product Type', listing.productType),
          ('Quantity', formatKg(listing.listedQuantity)),
          ('Price', '₹${listing.askingPrice.round()}/kg'),
          ('Market today', market == null ? '—' : '₹${market.round()}/kg'),
          ('Listing value', formatRupees(listing.value)),
        ]),
        if (terms != null) ...[
          const SheetSection('Terms'),
          _card([
            (
              expired ? 'Was open' : 'Available',
              '${formatShortDate(terms.availableFrom)} '
                  '${formatTime(terms.availableFrom)} – '
                  '${formatShortDate(terms.availableUntil)} '
                  '${formatTime(terms.availableUntil)}',
            ),
            (
              'Delivery',
              terms.delivery.label +
                  (terms.location == null ? '' : ' · ${terms.location}'),
            ),
            (
              'Payment',
              terms.paymentTiming.label +
                  (terms.paymentMethods.isEmpty
                      ? ''
                      : ' · ${terms.paymentMethods.join(', ')}'),
            ),
            ('Visible to', terms.visibility.label),
            (
              'Contact',
              (terms.contactMethods.isEmpty
                      ? '—'
                      : terms.contactMethods.join(', ')) +
                  (terms.showPhone ? ' · number shown' : ''),
            ),
            ('Notes', terms.notes ?? '—'),
          ]),
        ],
        if (listing.allocations.isNotEmpty) ...[
          const SheetSection('Lots used'),
          _card([
            for (final a in listing.allocations)
              (_lotLabel(a.stockId), formatKg(a.quantity)),
          ]),
        ],
      ],
    );
  }

  String _lotLabel(String stockId) {
    final stock = inventory.stockById(stockId);
    if (stock == null) return 'Deleted lot';
    return '${stock.lotNumber} · ${formatDate(stock.productionDate)}';
  }

  Widget _card(List<(String, String)> rows) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(
                border: i == rows.length - 1
                    ? null
                    : const Border(
                        bottom: BorderSide(color: Color(0xFFE5EAE6)),
                      ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      rows[i].$1,
                      style: const TextStyle(
                        fontSize: 13,
                        color: SheetStyle.labelColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      rows[i].$2,
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
