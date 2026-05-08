// lib/core/models/branch_product.dart

// ── BranchProduct ─────────────────────────────────────────────────────────────
// Per-branch override for a product: price, stock, availability.
// Mirrors the branch_products table.

class BranchProduct {
  final String id;
  final String branchId;
  final String businessId;
  final String productId;
  final double? priceOverride;   // null = use products.price
  final bool trackInventory;
  final int stockQuantity;
  final int lowStockThreshold;
  final bool isAvailable;
  final bool isActive;
  final DateTime updatedAt;

  const BranchProduct({
    required this.id,
    required this.branchId,
    required this.businessId,
    required this.productId,
    this.priceOverride,
    this.trackInventory = false,
    this.stockQuantity = 0,
    this.lowStockThreshold = 5,
    this.isAvailable = true,
    this.isActive = true,
    required this.updatedAt,
  });

  factory BranchProduct.fromMap(Map<String, dynamic> map) => BranchProduct(
        id:                 map['id']                  as String,
        branchId:           map['branch_id']           as String,
        businessId:         map['business_id']         as String,
        productId:          map['product_id']          as String,
        priceOverride:      (map['price_override'] as num?)?.toDouble(),
        trackInventory:     map['track_inventory']     as bool? ?? false,
        stockQuantity:      map['stock_quantity']      as int?  ?? 0,
        lowStockThreshold:  map['low_stock_threshold'] as int?  ?? 5,
        isAvailable:        map['is_available']        as bool? ?? true,
        isActive:           map['is_active']           as bool? ?? true,
        updatedAt:          DateTime.parse(map['updated_at'] as String),
      );

  Map<String, dynamic> toMap() => {
        'branch_id':           branchId,
        'business_id':         businessId,
        'product_id':          productId,
        'price_override':      priceOverride,
        'track_inventory':     trackInventory,
        'stock_quantity':      stockQuantity,
        'low_stock_threshold': lowStockThreshold,
        'is_available':        isAvailable,
        'is_active':           isActive,
      };

  BranchProduct copyWith({
    double? priceOverride,
    bool? trackInventory,
    int? stockQuantity,
    int? lowStockThreshold,
    bool? isAvailable,
    bool? isActive,
  }) =>
      BranchProduct(
        id:                id,
        branchId:          branchId,
        businessId:        businessId,
        productId:         productId,
        priceOverride:     priceOverride     ?? this.priceOverride,
        trackInventory:    trackInventory    ?? this.trackInventory,
        stockQuantity:     stockQuantity     ?? this.stockQuantity,
        lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
        isAvailable:       isAvailable       ?? this.isAvailable,
        isActive:          isActive          ?? this.isActive,
        updatedAt:         DateTime.now(),
      );

  bool get isLowStock =>
      trackInventory && stockQuantity <= lowStockThreshold;
}

// ── ResolvedProduct ───────────────────────────────────────────────────────────
// Merges business-level Product with BranchProduct overrides.
// Populated from the branch_products_resolved DB view.
// This is what the POS screen, cart, and inventory use — never raw Product.

class ResolvedProduct {
  final String branchProductId;
  final String branchId;
  final String businessId;
  final String productId;
  final String name;
  final String? description;
  final String? sku;
  final String? barcode;
  final String? imageUrl;
  final String? categoryId;
  final String? categoryName;

  // Resolved price: priceOverride ?? basePrice
  final double price;
  final double? priceOverride;
  final double basePrice;

  final bool trackInventory;
  final int stockQuantity;
  final int lowStockThreshold;
  final bool isAvailable;
  final bool isActive;
  final DateTime updatedAt;

  const ResolvedProduct({
    required this.branchProductId,
    required this.branchId,
    required this.businessId,
    required this.productId,
    required this.name,
    this.description,
    this.sku,
    this.barcode,
    this.imageUrl,
    this.categoryId,
    this.categoryName,
    required this.price,
    this.priceOverride,
    required this.basePrice,
    this.trackInventory = false,
    this.stockQuantity = 0,
    this.lowStockThreshold = 5,
    this.isAvailable = true,
    this.isActive = true,
    required this.updatedAt,
  });

  factory ResolvedProduct.fromMap(Map<String, dynamic> map) => ResolvedProduct(
        branchProductId:   map['branch_product_id'] as String,
        branchId:          map['branch_id']          as String,
        businessId:        map['business_id']        as String,
        productId:         map['product_id']         as String,
        name:              map['name']               as String,
        description:       map['description']        as String?,
        sku:               map['sku']                as String?,
        barcode:           map['barcode']            as String?,
        imageUrl:          map['image_url']          as String?,
        categoryId:        map['category_id']        as String?,
        categoryName:      map['category_name']      as String?,
        price:             (map['price'] as num).toDouble(),
        priceOverride:     (map['price_override'] as num?)?.toDouble(),
        basePrice:         (map['base_price'] as num).toDouble(),
        trackInventory:    map['track_inventory']     as bool? ?? false,
        stockQuantity:     map['stock_quantity']      as int?  ?? 0,
        lowStockThreshold: map['low_stock_threshold'] as int?  ?? 5,
        isAvailable:       map['is_available']        as bool? ?? true,
        isActive:          map['is_active']           as bool? ?? true,
        updatedAt:         DateTime.parse(map['updated_at'] as String),
      );

  bool get hasCustomPrice => priceOverride != null;
  bool get isLowStock =>
      trackInventory && stockQuantity <= lowStockThreshold;
  bool get isOutOfStock => trackInventory && stockQuantity <= 0;

  String get category => categoryName ?? '';

  ResolvedProduct copyWith({
    double? price,
    bool? isAvailable,
    int? stockQuantity,
  }) =>
      ResolvedProduct(
        branchProductId:   branchProductId,
        branchId:          branchId,
        businessId:        businessId,
        productId:         productId,
        name:              name,
        description:       description,
        sku:               sku,
        barcode:           barcode,
        imageUrl:          imageUrl,
        categoryId:        categoryId,
        categoryName:      categoryName,
        price:             price          ?? this.price,
        priceOverride:     priceOverride,
        basePrice:         basePrice,
        trackInventory:    trackInventory,
        stockQuantity:     stockQuantity  ?? this.stockQuantity,
        lowStockThreshold: lowStockThreshold,
        isAvailable:       isAvailable    ?? this.isAvailable,
        isActive:          isActive,
        updatedAt:         DateTime.now(),
      );
}