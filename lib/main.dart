
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'database/database_helper.dart';

void main() {
  runApp(
    ChangeNotifierProvider(
      create: (_) => OutfitProvider()..initialize(),
      child: const OutfitkuApp(),
    ),
  );
}

// =====================================================
// 1. MODEL OUTFIT
// =====================================================

class Outfit {
  final int id;
  final String name;
  final String category;
  final String description;
  final double price;
  final String? imagePath;
  final double rating;
  final Color imageColor;
  final bool hasSizes;

  const Outfit({
    required this.id,
    required this.name,
    required this.category,
    required this.description,
    required this.price,
    this.imagePath,
    required this.rating,
    required this.imageColor,
    this.hasSizes = true,
  });
}

// =====================================================
// 2. PROVIDER / STATE MANAGEMENT
// =====================================================

class OutfitProvider extends ChangeNotifier {
  final DatabaseHelper database = DatabaseHelper.instance;
  List<Outfit> products = [];
  bool isLoading = true;
  String? databaseError;

  final Map<int, int> cart = {};
  final Set<int> wishlist = {};
  final Map<int, String> selectedSizes = {};
  final Map<int, String> selectedColors = {};
  final Map<String, Map<String, int>> _variantCache = {};
  List<Map<String, dynamic>> orderHistory = [];
  final Map<int, List<Map<String, dynamic>>> orderItemsCache = {};

  final List<Outfit> _sampleProducts = const [
    Outfit(id: 1, name: 'NoTimeToHell Black T-Shirt', category: 'Atasan', description: 'Kaos oversized dengan bahan cotton premium. Nyaman digunakan sehari-hari dengan desain minimalis.', price: 100000, imagePath: 'assets/images/product_1_black_tshirt.webp', rating: 4.9, imageColor: Color(0xFFF0F0F0)),
    Outfit(id: 2, name: 'NoTimeToHell White Shirt', category: 'Atasan', description: 'Kemeja putih dengan desain clean dan modern. Cocok untuk acara formal maupun casual.', price: 100000, imagePath: 'assets/images/product_2_white_tshirt.webp', rating: 4.8, imageColor: Color(0xFFEAEAEA)),
    Outfit(id: 3, name: 'Wide Leg Pants', category: 'Bawahan', description: 'Celana wide leg dengan potongan modern. Memberikan tampilan stylish dan nyaman.', price: 150000, imagePath: 'assets/images/product_3_pants.webp', rating: 4.9, imageColor: Color(0xFFEDEDED)),
    Outfit(id: 4, name: 'Sweatshirt', category: 'Outerwear', description: 'Sweatshirt minimalis dengan bahan lembut dan nyaman. Pilihan sempurna untuk gaya streetwear.', price: 120000, imagePath: 'assets/images/product_4_black_tshirt.webp', rating: 4.7, imageColor: Color(0xFFF1F1F1)),
    Outfit(id: 5, name: 'Necklace NTTH', category: 'Aksesoris', description: 'Aksesoris dengan desain elegan dan minimalis. Cocok digunakan untuk berbagai kesempatan.', price: 120000, imagePath: 'assets/images/product_5_necklace.webp', rating: 4.9, imageColor: Color(0xFFE8E8E8), hasSizes: false),
    Outfit(id: 6, name: 'Jersey', category: 'Atasan', description: 'Jersey dengan desain klasik yang mudah dipadukan dengan berbagai jenis outfit.', price: 170000, imagePath: 'assets/images/product_6_jersey.webp', rating: 4.8, imageColor: Color(0xFFEDEDED)),
    Outfit(id: 7, name: 'Sling Bag', category: 'Outerwear', description: 'Sling Bag dengan desain modern untuk melengkapi gaya sehari-hari.', price: 140000, imagePath: 'assets/images/product_7_bag.webp', rating: 4.8, imageColor: Color(0xFFE5E5E5), hasSizes: false),
    Outfit(id: 8, name: 'NoTimeToHeel Black Tshirt', category: 'Atasan', description: 'Kaos article terbaru dengan model timeless yang mudah dipadukan dengan berbagai atasan.', price: 100000, imagePath: 'assets/images/product_8_tshirt.png', rating: 4.7, imageColor: Color(0xFFEAEAEA)),
  ];

  Future<void> initialize() async {
    try {
      await database.initializeWithProducts(_sampleProducts.map((p) => {
        'id': p.id, 'name': p.name, 'category': p.category,
        'description': p.description, 'price': p.price.toInt(),
        'image': p.imagePath ?? '', 'rating': p.rating,
        'image_color': p.imageColor.value, 'has_sizes': p.hasSizes ? 1 : 0,
      }).toList());
      await loadProducts();
      await loadOrderHistory();
    } catch (e) {
      databaseError = e.toString();
      products = _sampleProducts;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadProducts() async {
    final rows = await database.getProducts();
    products = rows.map((row) => Outfit(
      id: row['id'] as int,
      name: row['name'] as String,
      category: row['category'] as String,
      description: (row['description'] ?? '') as String,
      price: (row['price'] as num).toDouble(),
      imagePath: row['image'] as String?,
      rating: (row['rating'] as num?)?.toDouble() ?? 0,
      imageColor: Color((row['image_color'] as int?) ?? 0xFFF0F0F0),
      hasSizes: (row['has_sizes'] as int? ?? 1) == 1,
    )).toList();
    _variantCache.clear();
    for (final product in products) {
      final variants = await database.getVariants(product.id);
      for (final variant in variants) {
        _variantCache['${product.id}_${variant['size']}_${variant['color']}'] = {
          'id': variant['id'] as int,
          'stock': variant['stock'] as int,
        };
      }
    }
  }

  String _sizeKey(Outfit outfit, String size) => outfit.hasSizes ? size : '-';
  String _variantKey(Outfit outfit, String size, String color) => '${outfit.id}_${_sizeKey(outfit, size)}_$color';

  int stockFor(Outfit outfit, String size, [String color = 'Black']) {
    return _variantCache[_variantKey(outfit, size, color)]?['stock'] ?? 0;
  }

  Future<bool> addToCart(Outfit outfit, String size, {String color = 'Black'}) async {
    final key = _variantKey(outfit, size, color);
    final variant = _variantCache[key];
    if (variant == null || (cart[outfit.id] ?? 0) + 1 > (variant['stock'] ?? 0)) return false;
    cart[outfit.id] = (cart[outfit.id] ?? 0) + 1;
    selectedSizes[outfit.id] = _sizeKey(outfit, size);
    selectedColors[outfit.id] = color;
    notifyListeners();
    return true;
  }

  void removeFromCart(int id) {
    cart.remove(id); selectedSizes.remove(id); selectedColors.remove(id); notifyListeners();
  }

  Future<bool> increaseQuantity(int id) async {
    final product = products.firstWhere((p) => p.id == id);
    final size = selectedSizes[id] ?? (product.hasSizes ? 'M' : '-');
    final color = selectedColors[id] ?? 'Black';
    if ((cart[id] ?? 0) + 1 > stockFor(product, size, color)) return false;
    cart[id] = (cart[id] ?? 0) + 1; notifyListeners(); return true;
  }

  void decreaseQuantity(int id) {
    if (!cart.containsKey(id)) return;
    if (cart[id]! > 1) { cart[id] = cart[id]! - 1; }
    else { removeFromCart(id); return; }
    notifyListeners();
  }

  void toggleWishlist(int id) {
    if (wishlist.contains(id)) { wishlist.remove(id); } else { wishlist.add(id); }
    notifyListeners();
  }

  bool isFavorite(int id) => wishlist.contains(id);
  List<Outfit> get cartProducts => products.where((p) => cart.containsKey(p.id)).toList();
  List<Outfit> get wishlistProducts => products.where((p) => wishlist.contains(p.id)).toList();
  int get cartCount => cart.values.fold(0, (sum, quantity) => sum + quantity);
  double get totalPrice => cartProducts.fold(0, (sum, p) => sum + p.price * (cart[p.id] ?? 0));

  Future<void> loadOrderHistory() async {
    orderHistory = await database.getOrders();
    orderItemsCache.clear();
    for (final order in orderHistory) {
      final id = order['id'] as int;
      orderItemsCache[id] = await database.getOrderItems(id);
    }
    notifyListeners();
  }

  Future<bool> checkout(String paymentMethod) async {
    final items = <Map<String, dynamic>>[];
    for (final product in cartProducts) {
      final size = selectedSizes[product.id] ?? (product.hasSizes ? 'M' : '-');
      final color = selectedColors[product.id] ?? 'Black';
      final variant = _variantCache[_variantKey(product, size, color)];
      if (variant == null) return false;
      items.add({
        'variant_id': variant['id']!,
        'product_id': product.id,
        'product_name': product.name,
        'size': size,
        'color': color,
        'price': product.price.toInt(),
        'quantity': cart[product.id]!,
      });
    }
    final orderId = await database.checkout(
      items: items,
      paymentMethod: paymentMethod,
      total: totalPrice.toInt(),
    );
    if (orderId == null) {
      await loadProducts();
      notifyListeners();
      return false;
    }
    for (final product in cartProducts) {
      final size = selectedSizes[product.id] ?? (product.hasSizes ? 'M' : '-');
      final color = selectedColors[product.id] ?? 'Black';
      final key = _variantKey(product, size, color);
      if (_variantCache[key] != null) {
        _variantCache[key]!['stock'] = _variantCache[key]!['stock']! - cart[product.id]!;
      }
    }
    cart.clear();
    selectedSizes.clear();
    selectedColors.clear();
    await loadOrderHistory();
    notifyListeners();
    return true;
  }

}

// =====================================================
// 3. FORMAT HARGA
// =====================================================

String formatRupiah(num price) {
  String value = price.toInt().toString();
  String result = '';

  for (int i = 0; i < value.length; i++) {
    result += value[i];

    int remaining = value.length - i - 1;

    if (remaining > 0 && remaining % 3 == 0) {
      result += '.';
    }
  }

  return 'Rp $result';
}

// =====================================================
// 4. THEME APLIKASI
// =====================================================

class OutfitkuApp extends StatelessWidget {
  const OutfitkuApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Outfitku',
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Roboto',
        scaffoldBackgroundColor: Colors.white,
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.black,
          primary: Colors.black,
          surface: Colors.white,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          elevation: 0,
        ),
      ),
      home: const MainNavigation(),
    );
  }
}

// =====================================================
// 5. MAIN NAVIGATION
// =====================================================

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int selectedIndex = 0;

  final List<Widget> pages = const [
    HomePage(),
    WishlistPage(),
    CartPage(),
    ProfilePage(),
  ];

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<OutfitProvider>();

    return Scaffold(
      body: IndexedStack(
        index: selectedIndex,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) {
          setState(() {
            selectedIndex = index;
          });
        },
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFEAEAEA),
        elevation: 8,
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          const NavigationDestination(
            icon: Icon(Icons.favorite_border),
            selectedIcon: Icon(Icons.favorite),
            label: 'Wishlist',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: provider.cartCount > 0,
              label: Text('${provider.cartCount}'),
              child: const Icon(Icons.shopping_bag_outlined),
            ),
            selectedIcon: const Icon(Icons.shopping_bag),
            label: 'Cart',
          ),
          const NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

// =====================================================
// 6. WIDGET GAMBAR PRODUK SEMENTARA
// =====================================================

class OutfitImage extends StatelessWidget {
  final Outfit outfit;
  final double? height;

  const OutfitImage({
    super.key,
    required this.outfit,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: height,
        width: double.infinity,
        color: outfit.imageColor,
        child: outfit.imagePath != null
            ? Image.asset(
                outfit.imagePath!,
                width: double.infinity,
                height: height,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return const Center(
                    child: Icon(
                      Icons.image_not_supported_outlined,
                      size: 42,
                      color: Colors.grey,
                    ),
                  );
                },
              )
            : const Center(
                child: Icon(
                  Icons.image_outlined,
                  size: 42,
                  color: Colors.grey,
                ),
              ),
      ),
    );
  }
}

// =====================================================
// 7. HOME PAGE
// =====================================================

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String selectedCategory = 'Semua';
  String searchQuery = '';

  final List<String> categories = [
    'Semua',
    'Atasan',
    'Bawahan',
    'Outerwear',
    'Dress',
    'Aksesoris',
  ];

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<OutfitProvider>();

    if (provider.isLoading) {
      return const Center(child: CircularProgressIndicator(color: Colors.black));
    }

    final filteredProducts = provider.products.where((product) {
      final matchesCategory = selectedCategory == 'Semua' ||
          product.category == selectedCategory;

      final matchesSearch =
          product.name.toLowerCase().contains(searchQuery.toLowerCase());

      return matchesCategory && matchesSearch;
    }).toList();

    return SafeArea(
      child: CustomScrollView(
        slivers: [
          // HEADER
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.checkroom,
                      color: Colors.white,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'OUTFITKU',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.5,
                        ),
                      ),
                      Text(
                        'YOUR STYLE, YOUR CHOICE.',
                        style: TextStyle(
                          fontSize: 9,
                          letterSpacing: 1,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () {},
                    icon: const Icon(Icons.notifications_none, size: 26),
                  ),
                ],
              ),
            ),
          ),

          // GREETING DAN SEARCH
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Find Your Style.',
                    style: TextStyle(
                      fontSize: 29,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 5),
                  const Text(
                    'Discover outfits that define you.',
                    style: TextStyle(
                      color: Colors.grey,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    onChanged: (value) {
                      setState(() {
                        searchQuery = value;
                      });
                    },
                    decoration: InputDecoration(
                      hintText: 'Cari outfit favoritmu...',
                      prefixIcon: const Icon(Icons.search),
                      filled: true,
                      fillColor: const Color(0xFFF3F3F3),
                      contentPadding: const EdgeInsets.symmetric(
                        vertical: 15,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          
// BANNER
SliverToBoxAdapter(
  child: Container(
    margin: const EdgeInsets.symmetric(horizontal: 20),
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      image: const DecorationImage(
        image: AssetImage('assets/images/banner_outfit.jpg'),
        fit: BoxFit.cover,
      ),
    ),
    child: Stack(
      children: [
        // Lapisan gelap agar tulisan tetap terlihat
        Positioned.fill(
          child: Container(
            color: Colors.black.withOpacity(0.45),
          ),
        ),

        // Isi banner
        const Padding(
          padding: EdgeInsets.all(22),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'NEW COLLECTION',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                        letterSpacing: 2,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Upgrade Your Style',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 23,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 10),
                    Text(
                      'Explore our latest fashion collection.',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                      ),
                    ),
                    SizedBox(height: 14),
                    Text(
                      'SHOP NOW  →',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  ),
),


          // CATEGORY TITLE
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 25, 20, 12),
              child: Row(
                children: [
                  const Text(
                    'Categories',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${categories.length - 1} Categories',
                    style: const TextStyle(
                      color: Colors.grey,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // CATEGORY LIST
          SliverToBoxAdapter(
            child: SizedBox(
              height: 42,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                scrollDirection: Axis.horizontal,
                itemCount: categories.length,
                separatorBuilder: (_, __) => const SizedBox(width: 9),
                itemBuilder: (context, index) {
                  final category = categories[index];
                  final isSelected = selectedCategory == category;

                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        selectedCategory = category;
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected ? Colors.black : Colors.white,
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(color: Colors.black),
                      ),
                      child: Text(
                        category,
                        style: TextStyle(
                          color: isSelected ? Colors.white : Colors.black,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),

          // PRODUCT TITLE
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 25, 20, 14),
              child: Row(
                children: [
                  const Text(
                    'Popular Outfits',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${filteredProducts.length} Products',
                    style: const TextStyle(
                      color: Colors.grey,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // PRODUCT GRID
          if (filteredProducts.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(40),
                child: Center(
                  child: Text('Produk tidak ditemukan.'),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverGrid(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final product = filteredProducts[index];

                    return ProductCard(outfit: product);
                  },
                  childCount: filteredProducts.length,
                ),
                gridDelegate:
                    const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 13,
                  childAspectRatio: 0.63,
                ),
              ),
            ),

          const SliverToBoxAdapter(
            child: SizedBox(height: 25),
          ),
        ],
      ),
    );
  }
}

// =====================================================
// 8. PRODUCT CARD
// =====================================================

class ProductCard extends StatelessWidget {
  final Outfit outfit;

  const ProductCard({
    super.key,
    required this.outfit,
  });

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<OutfitProvider>();
    final favorite = provider.isFavorite(outfit.id);

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => DetailPage(outfit: outfit),
          ),
        );
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              children: [
                OutfitImage(outfit: outfit),
                Positioned(
                  top: 8,
                  right: 8,
                  child: GestureDetector(
                    onTap: () {
                      provider.toggleWishlist(outfit.id);
                    },
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        favorite ? Icons.favorite : Icons.favorite_border,
                        size: 19,
                        color: favorite ? Colors.red : Colors.black,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 9),
          Text(
            outfit.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(Icons.star, color: Colors.amber, size: 15),
              const SizedBox(width: 3),
              Text(
                outfit.rating.toString(),
                style: const TextStyle(fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            formatRupiah(outfit.price),
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

// =====================================================
// 9. DETAIL PAGE
// =====================================================

class DetailPage extends StatefulWidget {
  final Outfit outfit;

  const DetailPage({
    super.key,
    required this.outfit,
  });

  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  String selectedSize = 'M';

  final List<String> sizes = ['S', 'M', 'L', 'XL'];

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<OutfitProvider>();
    final outfit = widget.outfit;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Product Details',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            onPressed: () {
              provider.toggleWishlist(outfit.id);
            },
            icon: Icon(
              provider.isFavorite(outfit.id)
                  ? Icons.favorite
                  : Icons.favorite_border,
              color: provider.isFavorite(outfit.id)
                  ? Colors.red
                  : Colors.black,
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            OutfitImage(
              outfit: outfit,
              height: 330,
            ),
            const SizedBox(height: 22),
            Text(
              outfit.category.toUpperCase(),
              style: const TextStyle(
                color: Colors.grey,
                letterSpacing: 2,
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              outfit.name,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.star, color: Colors.amber),
                const SizedBox(width: 5),
                Text('${outfit.rating} / 5.0'),
              ],
            ),
            const SizedBox(height: 15),
            Text(
              formatRupiah(outfit.price),
              style: const TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Divider(height: 35),
            const Text(
              'Description',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              outfit.description,
              style: const TextStyle(
                color: Colors.grey,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 25),
            if (outfit.hasSizes) ...[
              const Text('Select Size', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              Row(
                children: sizes.map((size) {
                  final selected = selectedSize == size;
                  final stock = provider.stockFor(outfit, size);
                  final unavailable = stock <= 0;
                  return GestureDetector(
                    onTap: unavailable ? null : () => setState(() => selectedSize = size),
                    child: Container(
                      margin: const EdgeInsets.only(right: 12), width: 48, height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: unavailable ? Colors.grey.shade200 : (selected ? Colors.black : Colors.white),
                        border: Border.all(color: unavailable ? Colors.grey.shade300 : Colors.black),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(size, style: TextStyle(
                        color: unavailable ? Colors.grey : (selected ? Colors.white : Colors.black),
                        fontWeight: FontWeight.bold,
                        decoration: unavailable ? TextDecoration.lineThrough : null,
                      )),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
            ],
            Text(
              'Warna: Black  •  Stok tersedia: ${provider.stockFor(outfit, selectedSize)} pcs',
              style: const TextStyle(color: Colors.grey, fontSize: 13),
            ),
            const SizedBox(height: 30),
            SizedBox(
              width: double.infinity,
              height: 53,
              child: ElevatedButton.icon(
                onPressed: provider.stockFor(outfit, selectedSize) <= 0 ? null : () async {
                  final added = await provider.addToCart(outfit, selectedSize);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(added ? '${outfit.name} ditambahkan ke keranjang!' : 'Stok tidak mencukupi.'),
                  ));
                },
                icon: const Icon(Icons.shopping_bag_outlined),
                label: const Text('ADD TO CART'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.black,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =====================================================
// 10. CART PAGE
// =====================================================

class CartPage extends StatelessWidget {
  const CartPage({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<OutfitProvider>();
    final products = provider.cartProducts;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'My Cart',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: products.isEmpty
          ? const EmptyState(
              icon: Icons.shopping_bag_outlined,
              title: 'Your Cart is Empty',
              subtitle: 'Yuk temukan outfit favoritmu!',
            )
          : Column(
              children: [
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.all(20),
                    itemCount: products.length,
                    itemBuilder: (context, index) {
                      final outfit = products[index];
                      final quantity = provider.cart[outfit.id] ?? 0;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 15),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF5F5F5),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 90,
                              height: 105,
                              child: OutfitImage(outfit: outfit),
                            ),
                            const SizedBox(width: 13),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    outfit.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    '${outfit.hasSizes ? 'Size: ${provider.selectedSizes[outfit.id] ?? "M"}' : 'One Size'} • Black',
                                    style: const TextStyle(
                                      color: Colors.grey,
                                      fontSize: 12,
                                    ),
                                  ),
                                  const SizedBox(height: 7),
                                  Text(
                                    formatRupiah(outfit.price),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      quantityButton(
                                        icon: Icons.remove,
                                        onTap: () {
                                          provider.decreaseQuantity(outfit.id);
                                        },
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                        ),
                                        child: Text('$quantity'),
                                      ),
                                      quantityButton(
                                        icon: Icons.add,
                                        onTap: () async {
                                          final added = await provider.increaseQuantity(outfit.id);
                                          if (!added && context.mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              const SnackBar(content: Text('Jumlah melebihi stok tersedia.')),
                                            );
                                          }
                                        },
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () {
                                provider.removeFromCart(outfit.id);
                              },
                              icon: const Icon(
                                Icons.delete_outline,
                                color: Colors.red,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.06),
                        blurRadius: 10,
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Total Price'),
                          Text(
                            formatRupiah(provider.totalPrice),
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 17),
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: ElevatedButton(
                          onPressed: () {
                            Navigator.push(context, MaterialPageRoute(
                              builder: (_) => const CheckoutPage(),
                            ));
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.black,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'CHECKOUT',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1,
                            ),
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

// =====================================================
// CHECKOUT DAN METODE PEMBAYARAN
// =====================================================

class CheckoutPage extends StatefulWidget {
  const CheckoutPage({super.key});

  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  String selectedPayment = 'QRIS';
  bool isProcessing = false;

  final List<Map<String, dynamic>> paymentMethods = const [
    {'name': 'QRIS', 'detail': 'Pembayaran melalui scan QR', 'icon': Icons.qr_code_2},
    {'name': 'Transfer BCA', 'detail': 'Transfer bank', 'icon': Icons.account_balance},
    {'name': 'E-Wallet', 'detail': 'OVO, GoPay, atau DANA', 'icon': Icons.account_balance_wallet_outlined},
    {'name': 'COD', 'detail': 'Bayar saat pesanan diterima', 'icon': Icons.local_shipping_outlined},
  ];

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<OutfitProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Checkout', style: TextStyle(fontWeight: FontWeight.bold))),
      body: SafeArea(
        child: Column(children: [
          Expanded(child: ListView(padding: const EdgeInsets.all(20), children: [
            const Text('Ringkasan Pesanan', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            ...provider.cartProducts.map((product) {
              final qty = provider.cart[product.id] ?? 0;
              final size = provider.selectedSizes[product.id] ?? (product.hasSizes ? 'M' : '-');
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: SizedBox(width: 54, height: 62, child: OutfitImage(outfit: product)),
                title: Text(product.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${product.hasSizes ? 'Size $size' : 'One Size'} • ${provider.selectedColors[product.id] ?? 'Black'} • Qty $qty'),
                trailing: Text(formatRupiah(product.price * qty), style: const TextStyle(fontWeight: FontWeight.bold)),
              );
            }),
            const Divider(height: 28),
            const Text('Metode Pembayaran', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ...paymentMethods.map((method) => Card(
              elevation: 0,
              color: selectedPayment == method['name'] ? const Color(0xFFF0F0F0) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: selectedPayment == method['name'] ? Colors.black : Colors.black12)),
              child: RadioListTile<String>(
                value: method['name'] as String,
                groupValue: selectedPayment,
                onChanged: (value) => setState(() => selectedPayment = value!),
                activeColor: Colors.black,
                secondary: Icon(method['icon'] as IconData, color: Colors.black),
                title: Text(method['name'] as String, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(method['detail'] as String),
              ),
            )),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: const Color(0xFFF5F5F5), borderRadius: BorderRadius.circular(12)),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('Total Pembayaran', style: TextStyle(fontWeight: FontWeight.bold)),
                Text(formatRupiah(provider.totalPrice), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 19)),
              ]),
            ),
            const SizedBox(height: 8),
            const Text('Catatan: metode pembayaran pada versi ini merupakan simulasi. Tidak ada transaksi uang sungguhan.', style: TextStyle(color: Colors.grey, fontSize: 12)),
          ])),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
            child: SizedBox(width: double.infinity, height: 52, child: ElevatedButton(
              onPressed: isProcessing || provider.cart.isEmpty ? null : () async {
                setState(() => isProcessing = true);
                final success = await provider.checkout(selectedPayment);
                if (!mounted) return;
                setState(() => isProcessing = false);
                if (success) {
                  Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const OrderSuccessPage()));
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Checkout gagal. Periksa kembali stok produk.')));
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: Colors.black, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              child: isProcessing ? const CircularProgressIndicator(color: Colors.white) : const Text('BUAT PESANAN', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1)),
            )),
          ),
        ]),
      ),
    );
  }
}

class OrderSuccessPage extends StatelessWidget {
  const OrderSuccessPage({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.check_circle, size: 82, color: Colors.green),
          const SizedBox(height: 18),
          const Text('Pesanan Berhasil!', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          const Text('Pesananmu sudah tersimpan di riwayat pesanan.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
          const SizedBox(height: 28),
          SizedBox(width: double.infinity, height: 50, child: ElevatedButton(
            onPressed: () => Navigator.of(context).popUntil((route) => route.isFirst),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.black, foregroundColor: Colors.white),
            child: const Text('KEMBALI KE BERANDA'),
          )),
          TextButton(onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const OrderHistoryPage())), child: const Text('Lihat Riwayat Pesanan')),
        ],
      ))),
    );
  }
}

class OrderHistoryPage extends StatelessWidget {
  const OrderHistoryPage({super.key});
  @override
  Widget build(BuildContext context) {
    final provider = context.watch<OutfitProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Riwayat Pesanan', style: TextStyle(fontWeight: FontWeight.bold))),
      body: provider.orderHistory.isEmpty
        ? const EmptyState(icon: Icons.receipt_long_outlined, title: 'Belum Ada Pesanan', subtitle: 'Pesanan yang sudah kamu checkout akan muncul di sini.')
        : ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: provider.orderHistory.length,
          itemBuilder: (context, index) {
            final order = provider.orderHistory[index];
            final id = order['id'] as int;
            final items = provider.orderItemsCache[id] ?? [];
            final date = DateTime.tryParse(order['order_date'] as String? ?? '')?.toLocal();
            final dateText = date == null ? '-' : '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
            return Card(
              margin: const EdgeInsets.only(bottom: 14), elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Colors.black12)),
              child: ExpansionTile(
                title: Text(order['order_code'] as String? ?? 'Pesanan #$id', style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('$dateText\n${order['payment_method']} • ${order['payment_status']}'),
                
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  const Divider(),
                  ...items.map((item) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(children: [
                      Expanded(child: Text('${item['product_name']}\n${item['size'] == '-' ? 'One Size' : 'Size ${item['size']}'} • ${item['color']} • x${item['quantity']}', style: const TextStyle(fontSize: 13))),
                      Text(formatRupiah((item['price'] as num).toDouble() * (item['quantity'] as int)), style: const TextStyle(fontWeight: FontWeight.w600)),
                    ]),
                  )),
                  const Divider(),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('Total', style: TextStyle(fontWeight: FontWeight.bold)), Text(formatRupiah((order['total'] as num).toDouble()), style: const TextStyle(fontWeight: FontWeight.w900))]),
                ],
              ),
            );
          },
        ),
    );
  }
}

// =====================================================
// 11. QUANTITY BUTTON
// =====================================================

Widget quantityButton({
  required IconData icon,
  required VoidCallback onTap,
}) {
  return InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(6),
    child: Container(
      width: 27,
      height: 27,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Icon(icon, size: 16),
    ),
  );
}

// =====================================================
// 12. WISHLIST PAGE
// =====================================================

class WishlistPage extends StatelessWidget {
  const WishlistPage({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<OutfitProvider>();
    final products = provider.wishlistProducts;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'My Wishlist',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: products.isEmpty
          ? const EmptyState(
              icon: Icons.favorite_border,
              title: 'No Favorites Yet',
              subtitle: 'Simpan outfit favoritmu di sini.',
            )
          : GridView.builder(
              padding: const EdgeInsets.all(20),
              itemCount: products.length,
              gridDelegate:
                  const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 13,
                mainAxisSpacing: 15,
                childAspectRatio: 0.63,
              ),
              itemBuilder: (context, index) {
                return ProductCard(outfit: products[index]);
              },
            ),
    );
  }
}

// =====================================================
// 13. PROFILE PAGE
// =====================================================

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<OutfitProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'My Profile',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            const SizedBox(height: 20),
            const CircleAvatar(
              radius: 55,
              backgroundColor: Colors.black,
              child: Icon(
                Icons.person,
                color: Colors.white,
                size: 60,
              ),
            ),
            const SizedBox(height: 15),
            const Text(
              'Outfitku User',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Text(
              'user@outfitku.com',
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 30),

            profileMenu(
              icon: Icons.shopping_bag_outlined,
              title: 'My Orders',
              onTap: () {
                Navigator.push(context, MaterialPageRoute(
                  builder: (_) => const OrderHistoryPage(),
                ));
              },
            ),

            profileMenu(
              icon: Icons.favorite_border,
              title: 'My Wishlist',
              trailing: '${provider.wishlist.length} items',
              onTap: () {},
            ),

            profileMenu(
              icon: Icons.location_on_outlined,
              title: 'Shipping Address',
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Fitur alamat akan dikembangkan.'),
                  ),
                );
              },
            ),

            profileMenu(
              icon: Icons.settings_outlined,
              title: 'Settings',
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Halaman pengaturan akan dikembangkan.'),
                  ),
                );
              },
            ),

            profileMenu(
              icon: Icons.info_outline,
              title: 'About Outfitku',
              onTap: () {
                showAboutDialog(
                  context: context,
                  applicationName: 'Outfitku',
                  applicationVersion: '1.0.0',
                  applicationLegalese: 'Your Style, Your Choice.',
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

// =====================================================
// 14. PROFILE MENU WIDGET
// =====================================================

Widget profileMenu({
  required IconData icon,
  required String title,
  String? trailing,
  required VoidCallback onTap,
}) {
  return ListTile(
    contentPadding: const EdgeInsets.symmetric(vertical: 5),
    leading: Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F0F0),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: Colors.black),
    ),
    title: Text(
      title,
      style: const TextStyle(fontWeight: FontWeight.w600),
    ),
    trailing: trailing != null
        ? Text(
            trailing,
            style: const TextStyle(color: Colors.grey),
          )
        : const Icon(Icons.chevron_right),
    onTap: onTap,
  );
}

// =====================================================
// 15. EMPTY STATE
// =====================================================

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 75,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 18),
            Text(
              title,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}
