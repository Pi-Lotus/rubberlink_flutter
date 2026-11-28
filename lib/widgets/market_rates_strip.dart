import 'package:flutter/material.dart';

import '../services/market_rates.dart';

/// Market rates on Home: heading with the published date, market tabs
/// (Agartala · Kottayam · Kochi), then one card with a row per product type,
/// its rate, and ▲▼ change since the day before.
class MarketRatesStrip extends StatefulWidget {
  /// Space to the left and right.
  final double sidePadding;

  const MarketRatesStrip({super.key, this.sidePadding = 0});

  @override
  State<MarketRatesStrip> createState() => _MarketRatesStripState();
}

class _MarketRatesStripState extends State<MarketRatesStrip> {
  static const Color green = Color(0xFF1F6B45);
  static const Color red = Color(0xFFB5473A);
  static const Color muted = Color(0xFF5D6A61);
  static const Color line = Color(0xFFE5EAE6);

  @override
  Widget build(BuildContext context) {
    final rates = MarketRates.ratesFor(MarketRates.selected);

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: widget.sidePadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Expanded(
                child: Text(
                  'Market rates',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
              Text(
                MarketRates.publishedOn,
                style: TextStyle(fontSize: 12, color: muted),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Market tabs.
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFFE7EDE8),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                for (final m in MarketRates.markets)
                  Expanded(
                    child: Semantics(
                      selected: MarketRates.selected == m,
                      button: true,
                      child: Material(
                        color: MarketRates.selected == m
                            ? Colors.white
                            : Colors.transparent,
                        elevation: MarketRates.selected == m ? 1 : 0,
                        borderRadius: BorderRadius.circular(9),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(9),
                          onTap: () => setState(() => MarketRates.selected = m),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              m,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: MarketRates.selected == m
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: MarketRates.selected == m
                                    ? green
                                    : muted,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // One row per product type.
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: line),
            ),
            child: Column(
              children: [
                if (rates.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(14),
                    child: Text(
                      'No rates for this market.',
                      style: TextStyle(fontSize: 13, color: muted),
                    ),
                  ),
                for (final (i, e) in rates.entries.indexed) ...[
                  if (i > 0) const Divider(height: 1, color: Color(0xFFF0F3F1)),
                  _row(e.key, e.value),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String type, double rate) {
    final change = MarketRates.changeFor(type);
    final (String text, Color color) = switch (change) {
      null => ('—', muted),
      final c when c.abs() < 0.5 => ('—', muted),
      final c when c > 0 => ('▲ ₹${c.round()}', green),
      final c => ('▼ ₹${c.abs().round()}', red),
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Text(
              type,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
          Text(
            '₹${rate.round()}',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: green,
            ),
          ),
          SizedBox(
            width: 56,
            child: Text(
              text,
              textAlign: TextAlign.right,
              semanticsLabel: change == null || change.abs() < 0.5
                  ? 'No change'
                  : change > 0
                  ? 'Up ${change.round()} rupees'
                  : 'Down ${change.abs().round()} rupees',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
