import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../models/stock_entry.dart';

class StockColors {
  static const Color available = Color(0xFF1F6B45);
  static const Color listed = Color(0xFFE59A1E);
  static const Color sold = Color(0xFF8A8F8B);
}

enum StockStatus {
  inStock,
  partlyListed,
  fullyListed,
  partlySold,
  soldOut;

  static StockStatus of(StockEntry stock, double listedQuantity) {
    const epsilon = 0.000001;
    final available = stock.remainingQuantity - listedQuantity;

    if (stock.remainingQuantity <= epsilon) return StockStatus.soldOut;
    // Everything not yet sold is waiting in listings.
    if (listedQuantity > epsilon && available <= epsilon) {
      return StockStatus.fullyListed;
    }
    if (listedQuantity > epsilon) return StockStatus.partlyListed;
    if (stock.soldQuantity > 0) return StockStatus.partlySold;
    return StockStatus.inStock;
  }

  String get label {
    switch (this) {
      case StockStatus.inStock:
        return 'Available';
      case StockStatus.partlyListed:
        return 'Partly listed';
      case StockStatus.fullyListed:
        return 'Fully listed';
      case StockStatus.partlySold:
        return 'Partly sold';
      case StockStatus.soldOut:
        return 'Sold out';
    }
  }
}

class StockStatusChip extends StatelessWidget {
  final StockStatus status;

  /// Smaller tag for list rows.
  final bool compact;

  const StockStatusChip({
    super.key,
    required this.status,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final (Color background, Color foreground) = switch (status) {
      StockStatus.inStock => (const Color(0xFFE6F2EA), StockColors.available),
      StockStatus.partlyListed => (
        const Color(0xFFFDF0D9),
        const Color(0xFF8A5A08),
      ),
      StockStatus.fullyListed => (StockColors.listed, Colors.white),
      StockStatus.partlySold => (
        const Color(0xFFE8EEF6),
        const Color(0xFF2F527A),
      ),
      StockStatus.soldOut => (const Color(0xFFEFEFEC), const Color(0xFF555955)),
    };

    return Container(
      padding: compact
          ? const EdgeInsets.symmetric(horizontal: 6, vertical: 2)
          : const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(compact ? 5 : 6),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          color: foreground,
          fontSize: compact ? 10 : 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Explains the bar colours once, e.g. at the top of the overview.
class StockColorKey extends StatelessWidget {
  const StockColorKey({super.key});

  @override
  Widget build(BuildContext context) {
    return const Wrap(
      spacing: 14,
      runSpacing: 4,
      children: [
        _KeyItem('Available', StockColors.available),
        _KeyItem('Listed', StockColors.listed),
        _KeyItem('Sold', StockColors.sold),
      ],
    );
  }
}

class _KeyItem extends StatelessWidget {
  final String label;
  final Color color;

  const _KeyItem(this.label, this.color);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: Colors.black54),
        ),
      ],
    );
  }
}

/// One bar split into available, listed and sold, with an optional legend.
class StockBreakdownBar extends StatelessWidget {
  final double total;
  final double sold;
  final double listed;
  final bool showLegend;
  final double height;

  const StockBreakdownBar({
    super.key,
    required this.total,
    required this.sold,
    required this.listed,
    this.showLegend = true,
    this.height = 8,
  });

  @override
  Widget build(BuildContext context) {
    final available = (total - sold - listed).clamp(0, double.infinity);

    int flexOf(double value) => total <= 0 ? 0 : (value / total * 1000).round();

    final segments = <(double, Color)>[
      (available.toDouble(), StockColors.available),
      (listed, StockColors.listed),
      (sold, StockColors.sold),
    ].where((segment) => flexOf(segment.$1) > 0).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(height / 2),
          child: SizedBox(
            height: height,
            child: Row(
              children: segments.isEmpty
                  ? [Expanded(child: Container(color: const Color(0xFFE5EAE6)))]
                  : segments
                        .map(
                          (segment) => Expanded(
                            flex: flexOf(segment.$1),
                            child: Container(color: segment.$2),
                          ),
                        )
                        .toList(),
            ),
          ),
        ),
        if (showLegend) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              _legend('Available', available.toDouble(), StockColors.available),
              _legend('Listed', listed, StockColors.listed),
              _legend('Sold', sold, StockColors.sold),
            ],
          ),
        ],
      ],
    );
  }

  Widget _legend(String label, double value, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          '$label ${formatKg(value)}',
          style: const TextStyle(fontSize: 12, color: Colors.black54),
        ),
      ],
    );
  }
}
