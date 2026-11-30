import 'package:flutter/material.dart';

import '../../services/account_service.dart';
import '../../services/market_service.dart';
import '../../services/online_deals.dart';
import '../../widgets/express_logo.dart';
import '../../widgets/market_rates_strip.dart';
import '../../widgets/square_tile.dart';
import '../account/account_page.dart';
import '../grower/express_page.dart';
import '../grower/khata_page.dart';
import '../grower/my_stock_page.dart';
import '../grower/parties_page.dart';
import '../grower/sell_page.dart';
import '../market/dealer_market_page.dart';

/// The dealer's home (B2): rates, then Market, My Stock, My Listings,
/// Parties and Khata (sales and purchases are tabs in Khata), and Express.
class DealerHomePage extends StatefulWidget {
  const DealerHomePage({super.key});

  @override
  State<DealerHomePage> createState() => _DealerHomePageState();
}

class _DealerHomePageState extends State<DealerHomePage> {
  static const green = Color(0xFF1F6B45);
  static const purple = Color(0xFF7A4FA3);

  int selectedIndex = 0;

  /// Opens a page and refreshes Home when coming back (e.g. the Market dot).
  Future<void> _go(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (mounted) setState(() {});
  }

  /// A deal waits on me, buying or selling (answer, weigh, pay, rate…),
  /// demo or real.
  bool get _marketNeedsMe {
    final market = MarketService.instance;
    return market.deals.any((d) => market.myTurn(d) != null) ||
        OnlineDeals.current.needsMe;
  }

  @override
  void initState() {
    super.initState();
    OnlineDeals.current.addListener(_refresh); // a real offer: the dot shows
  }

  @override
  void dispose() {
    OnlineDeals.current.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            const Icon(Icons.eco, color: green, size: 29),
            const SizedBox(width: 9),
            // Shrinks on narrow phones so the Dealer tag still fits.
            const Flexible(
              child: Text(
                'RubberLink',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 21,
                  color: green,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFEFE8F6),
                borderRadius: BorderRadius.circular(999),
              ),
              child: const Text(
                'Dealer',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: purple,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Notifications will be added here.'),
              ),
            ),
            icon: const Icon(Icons.notifications_none),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: IndexedStack(
        index: selectedIndex,
        children: [_home(), const AccountView()],
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: Colors.white,
        selectedIndex: selectedIndex,
        indicatorColor: const Color(0xFFDDEDE3),
        onDestinationSelected: (i) => setState(() => selectedIndex = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Account',
          ),
        ],
      ),
    );
  }

  Widget _grid(List<Widget> children) => GridView.count(
    crossAxisCount: 3,
    mainAxisSpacing: 10,
    crossAxisSpacing: 10,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    children: children,
  );

  Widget _heading(String t) => Text(
    t,
    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
  );

  Widget _home() {
    final name = AccountService.instance.account?.firstName ?? 'Dealer';
    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          Text(
            'Welcome, $name!',
            style: const TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1D2420),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Buy, store and sell rubber from one place.',
            style: TextStyle(fontSize: 14, color: Color(0xFF6B756F)),
          ),
          const SizedBox(height: 24),
          const MarketRatesStrip(),
          const SizedBox(height: 28),
          _heading('Your Workspace'),
          const SizedBox(height: 14),
          _grid([
            SquareTile(
              key: const Key('dealer-market'),
              title: 'Market',
              icon: Icons.travel_explore,
              color: const Color(0xFF2A7A8C),
              showDot: _marketNeedsMe,
              dotLabel: 'A deal needs you',
              onTap: () => _go(const DealerMarketPage()),
            ),
            SquareTile(
              title: 'My Stock',
              icon: Icons.inventory_2_outlined,
              color: const Color(0xFF3478A5),
              onTap: () => _go(const MyStockPage()),
            ),
            SquareTile(
              title: 'My Listings',
              icon: Icons.sell_outlined,
              color: green,
              onTap: () => _go(const SellPage()),
            ),
            SquareTile(
              title: 'Parties',
              icon: Icons.contact_page_outlined,
              color: purple,
              onTap: () => _go(const PartiesPage()),
            ),
            SquareTile(
              title: 'Khata',
              icon: Icons.menu_book_outlined,
              color: const Color(0xFFB27A25),
              onTap: () => _go(const KhataPage()),
            ),
          ]),
          const SizedBox(height: 24),
          _heading('Services'),
          const SizedBox(height: 14),
          _grid([
            Material(
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: Color(0xFFE5EAE6)),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => _go(const ExpressPage()),
                child: Semantics(
                  button: true,
                  label: 'Express',
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: ExpressWordmark(fontSize: 18),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}
