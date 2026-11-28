import 'package:flutter/material.dart';

import '../../core/storage/app_storage.dart';
import '../../widgets/express_logo.dart';
import '../../widgets/market_rates_strip.dart';
import '../../widgets/module_page.dart';
import '../../widgets/square_tile.dart';
import '../market/market_page.dart';
import 'express_page.dart';
import 'khata_page.dart';
import 'my_stock_page.dart';
import 'my_tappers_page.dart';
import 'parties_page.dart';
import 'sell_page.dart';

class GrowerHomePage extends StatefulWidget {
  const GrowerHomePage({super.key});

  @override
  State<GrowerHomePage> createState() => _GrowerHomePageState();
}

class _GrowerHomePageState extends State<GrowerHomePage> {
  int selectedIndex = 0;

  void openModule(String title, String description, IconData icon) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => GrowerModulePage(
          title: title,
          description: description,
          icon: icon,
        ),
      ),
    );
  }

  /// Opens a page and refreshes Home when coming back (e.g. the tappers dot).
  Future<void> _go(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            const Icon(Icons.eco, color: Color(0xFF1F6B45), size: 29),
            const SizedBox(width: 9),
            const Text(
              'RubberLink',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 21,
                color: Color(0xFF1F6B45),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Notifications will be added here.'),
                ),
              );
            },
            icon: const Icon(Icons.notifications_none),
          ),
          IconButton(
            onPressed: () {
              openModule(
                'Settings',
                'Manage your account and application preferences.',
                Icons.settings_outlined,
              );
            },
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: IndexedStack(
        index: selectedIndex,
        children: [_buildHome(), _buildCreateListing(), _buildAccount()],
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: Colors.white,
        selectedIndex: selectedIndex,
        indicatorColor: const Color(0xFFDDEDE3),
        onDestinationSelected: (index) {
          setState(() {
            selectedIndex = index;
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.add_circle_outline),
            selectedIcon: Icon(Icons.add_circle),
            label: 'Create',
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

  Widget _buildHome() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          const Text(
            'Welcome, Grower!',
            style: TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1D2420),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Manage your rubber business from one place.',
            style: TextStyle(fontSize: 14, color: Color(0xFF6B756F)),
          ),
          const SizedBox(height: 24),
          const MarketRatesStrip(),
          const SizedBox(height: 28),
          const Text(
            'Your Workspace',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 14),

          GridView.count(
            crossAxisCount: 3,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              SquareTile(
                title: 'My Stock',
                icon: Icons.inventory_2_outlined,
                color: const Color(0xFF3478A5),
                onTap: () => _go(const MyStockPage()),
              ),
              SquareTile(
                title: 'My Listings',
                icon: Icons.sell_outlined,
                color: const Color(0xFF1F6B45),
                onTap: () => _go(const SellPage()),
              ),
              SquareTile(
                title: 'Market',
                icon: Icons.travel_explore,
                color: const Color(0xFF2A7A8C),
                onTap: () => _go(const MarketPage()),
              ),
              SquareTile(
                title: 'Parties',
                icon: Icons.contact_page_outlined,
                color: const Color(0xFF7A4FA3),
                onTap: () => _go(const PartiesPage()),
              ),
              SquareTile(
                title: 'My Tappers',
                icon: Icons.groups_outlined,
                color: const Color(0xFFB04A63),
                onTap: () => _go(const MyTappersPage()),
              ),
              SquareTile(
                title: 'Khata',
                icon: Icons.menu_book_outlined,
                color: const Color(0xFFB27A25),
                onTap: () => _go(const KhataPage()),
              ),
            ],
          ),

          const SizedBox(height: 24),
          const Text(
            'Services',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 3,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              // Express: the Speed X wordmark.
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
            ],
          ),

          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildCreateListing() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.add_circle_outline,
              size: 60,
              color: Color(0xFF1F6B45),
            ),
            const SizedBox(height: 16),
            const Text(
              'Create a Listing',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Create a new rubber sale listing.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () {
                openModule(
                  'New Listing',
                  'The rubber sale listing form will be built here.',
                  Icons.add_business_outlined,
                );
              },
              child: const Text('Start Listing'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAccount() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircleAvatar(
              radius: 38,
              backgroundColor: Color(0xFFDDEDE3),
              child: Icon(Icons.person, size: 42, color: Color(0xFF1F6B45)),
            ),
            const SizedBox(height: 16),
            const Text(
              'Grower Account',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text('Your profile and business details will appear here.'),
            const SizedBox(height: 32),
            OutlinedButton.icon(
              onPressed: _confirmClearAll,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Clear all data'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFB5473A),
                side: const BorderSide(color: Color(0xFFE9C3BD)),
                minimumSize: const Size(0, 48),
                shape: const StadiumBorder(),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'For testing: removes everything saved on this phone.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Color(0xFF6B756F)),
            ),
          ],
        ),
      ),
    );
  }

  /// Asks first, then wipes stock, listings, Khata, tappers and Express.
  Future<void> _confirmClearAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear all data?'),
        content: const Text(
          'This deletes all your stock, listings, sales, purchases, tappers, '
          'wages and Express trips saved on this phone. It can’t be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep my data'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFB5473A),
            ),
            child: const Text('Clear everything'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await AppStorage.instance.clearAll();
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('All data cleared · fresh start')),
    );
  }
}
