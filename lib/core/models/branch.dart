// lib/core/models/branch.dart

// ── Branch ────────────────────────────────────────────────────────────────────

class Branch {
  final String id;
  final String businessId;
  final String name;
  final String? address;
  final String? phone;
  final bool isActive;
  final bool isMain;       // true = flagship/main branch
  final int sortOrder;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Branch({
    required this.id,
    required this.businessId,
    required this.name,
    this.address,
    this.phone,
    this.isActive = true,
    this.isMain = false,
    this.sortOrder = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Branch.fromMap(Map<String, dynamic> map) => Branch(
        id:         map['id']          as String,
        businessId: map['business_id'] as String,
        name:       map['name']        as String,
        address:    map['address']     as String?,
        phone:      map['phone']       as String?,
        isActive:   map['is_active']   as bool? ?? true,
        isMain:     map['is_main']     as bool? ?? false,
        sortOrder:  map['sort_order']  as int?  ?? 0,
        createdAt:  DateTime.parse(map['created_at'] as String),
        updatedAt:  DateTime.parse(map['updated_at'] as String),
      );

  Map<String, dynamic> toMap() => {
        'business_id': businessId,
        'name':        name,
        'address':     address,
        'phone':       phone,
        'is_active':   isActive,
        'is_main':     isMain,
        'sort_order':  sortOrder,
      };

  Branch copyWith({
    String? name,
    String? address,
    String? phone,
    bool? isActive,
    bool? isMain,
    int? sortOrder,
    DateTime? updatedAt,
  }) =>
      Branch(
        id:         id,
        businessId: businessId,
        name:       name       ?? this.name,
        address:    address    ?? this.address,
        phone:      phone      ?? this.phone,
        isActive:   isActive   ?? this.isActive,
        isMain:     isMain     ?? this.isMain,
        sortOrder:  sortOrder  ?? this.sortOrder,
        createdAt:  createdAt,
        updatedAt:  updatedAt  ?? this.updatedAt,
      );

  @override
  String toString() =>
      'Branch(id: $id, name: $name, businessId: $businessId, '
      'isMain: $isMain)';
}

// ── BranchConfig ──────────────────────────────────────────────────────────────
// All fields are nullable — null means "inherit from business_configs".
// Use EffectiveBranchConfig (below) for resolved values in the app.

class BranchConfig {
  final String id;
  final String branchId;
  final String businessId;

  // Nullable overrides
  final double? taxRate;
  final String? currency;
  final String? receiptFooter;
  final bool? allowDiscounts;
  final bool? requireTableOnOrder;
  final bool? enableKitchenDisplay;
  final bool? enableTableManagement;
  final int? numTables;
  final bool? enableBarcodeScanner;
  final bool? enableInventoryAlerts;
  final int? lowStockThreshold;
  final Map<String, dynamic>? rolePermissions;

  // Branch-only settings (no business equivalent)
  final String? printerIp;
  final int? printerPort;
  final String? lanServerIp;
  final int? lanServerPort;

  const BranchConfig({
    required this.id,
    required this.branchId,
    required this.businessId,
    this.taxRate,
    this.currency,
    this.receiptFooter,
    this.allowDiscounts,
    this.requireTableOnOrder,
    this.enableKitchenDisplay,
    this.enableTableManagement,
    this.numTables,
    this.enableBarcodeScanner,
    this.enableInventoryAlerts,
    this.lowStockThreshold,
    this.rolePermissions,
    this.printerIp,
    this.printerPort,
    this.lanServerIp,
    this.lanServerPort,
  });

  factory BranchConfig.fromMap(Map<String, dynamic> map) => BranchConfig(
        id:                    map['id']                       as String,
        branchId:              map['branch_id']                as String,
        businessId:            map['business_id']              as String,
        taxRate:               (map['tax_rate'] as num?)?.toDouble(),
        currency:              map['currency']                 as String?,
        receiptFooter:         map['receipt_footer']           as String?,
        allowDiscounts:        map['allow_discounts']          as bool?,
        requireTableOnOrder:   map['require_table_on_order']   as bool?,
        enableKitchenDisplay:  map['enable_kitchen_display']   as bool?,
        enableTableManagement: map['enable_table_management']  as bool?,
        numTables:             map['num_tables']               as int?,
        enableBarcodeScanner:  map['enable_barcode_scanner']   as bool?,
        enableInventoryAlerts: map['enable_inventory_alerts']  as bool?,
        lowStockThreshold:     map['low_stock_threshold']      as int?,
        rolePermissions:       map['role_permissions'] != null
            ? Map<String, dynamic>.from(
                map['role_permissions'] as Map)
            : null,
        printerIp:    map['printer_ip']      as String?,
        printerPort:  map['printer_port']    as int?,
        lanServerIp:  map['lan_server_ip']   as String?,
        lanServerPort: map['lan_server_port'] as int?,
      );

  Map<String, dynamic> toMap() => {
        'branch_id':               branchId,
        'business_id':             businessId,
        'tax_rate':                taxRate,
        'currency':                currency,
        'receipt_footer':          receiptFooter,
        'allow_discounts':         allowDiscounts,
        'require_table_on_order':  requireTableOnOrder,
        'enable_kitchen_display':  enableKitchenDisplay,
        'enable_table_management': enableTableManagement,
        'num_tables':              numTables,
        'enable_barcode_scanner':  enableBarcodeScanner,
        'enable_inventory_alerts': enableInventoryAlerts,
        'low_stock_threshold':     lowStockThreshold,
        'role_permissions':        rolePermissions,
        'printer_ip':              printerIp,
        'printer_port':            printerPort,
        'lan_server_ip':           lanServerIp,
        'lan_server_port':         lanServerPort,
      };
}

// ── EffectiveBranchConfig ─────────────────────────────────────────────────────
// Resolved config: branch overrides merged with business defaults.
// Populated from the effective_branch_config DB view — all fields are non-null.
// This is what the app actually uses at runtime.

class EffectiveBranchConfig {
  final String branchId;
  final String businessId;
  final String branchName;
  final String businessName;

  // Resolved (never null — always has a value from business or branch)
  final double taxRate;
  final String currency;
  final String? receiptFooter;
  final bool allowDiscounts;
  final bool requireTableOnOrder;
  final bool enableKitchenDisplay;
  final bool enableTableManagement;
  final int numTables;
  final bool enableBarcodeScanner;
  final bool enableInventoryAlerts;
  final int lowStockThreshold;
  final Map<String, dynamic> rolePermissions;

  // Branch-specific (can still be null if not configured)
  final String? printerIp;
  final int printerPort;
  final String? lanServerIp;
  final int lanServerPort;

  const EffectiveBranchConfig({
    required this.branchId,
    required this.businessId,
    required this.branchName,
    required this.businessName,
    required this.taxRate,
    required this.currency,
    this.receiptFooter,
    required this.allowDiscounts,
    required this.requireTableOnOrder,
    required this.enableKitchenDisplay,
    required this.enableTableManagement,
    required this.numTables,
    required this.enableBarcodeScanner,
    required this.enableInventoryAlerts,
    required this.lowStockThreshold,
    required this.rolePermissions,
    this.printerIp,
    this.printerPort = 9100,
    this.lanServerIp,
    this.lanServerPort = 8080,
  });

  factory EffectiveBranchConfig.fromMap(Map<String, dynamic> map) =>
      EffectiveBranchConfig(
        branchId:              map['branch_id']                as String,
        businessId:            map['business_id']              as String,
        branchName:            map['branch_name']              as String,
        businessName:          map['business_name']            as String,
        taxRate:               (map['tax_rate'] as num?)?.toDouble() ?? 0.0,
        currency:              map['currency']                 as String? ?? 'PHP',
        receiptFooter:         map['receipt_footer']           as String?,
        allowDiscounts:        map['allow_discounts']          as bool? ?? true,
        requireTableOnOrder:   map['require_table_on_order']   as bool? ?? false,
        enableKitchenDisplay:  map['enable_kitchen_display']   as bool? ?? false,
        enableTableManagement: map['enable_table_management']  as bool? ?? false,
        numTables:             map['num_tables']               as int?  ?? 0,
        enableBarcodeScanner:  map['enable_barcode_scanner']   as bool? ?? false,
        enableInventoryAlerts: map['enable_inventory_alerts']  as bool? ?? false,
        lowStockThreshold:     map['low_stock_threshold']      as int?  ?? 5,
        rolePermissions:       map['role_permissions'] != null
            ? Map<String, dynamic>.from(map['role_permissions'] as Map)
            : const {
                'cashier': ['pos', 'orders', 'utang'],
                'kitchen': ['kitchen'],
                'manager': ['pos', 'orders', 'kitchen', 'inventory', 'utang', 'reports'],
              },
        printerIp:    map['printer_ip']      as String?,
        printerPort:  map['printer_port']    as int?    ?? 9100,
        lanServerIp:  map['lan_server_ip']   as String?,
        lanServerPort: map['lan_server_port'] as int?   ?? 8080,
      );

  // Convenience
  bool get hasKitchen  => enableKitchenDisplay;
  bool get hasTables   => enableTableManagement && numTables > 0;
  bool get hasPrinter  => printerIp != null && printerIp!.isNotEmpty;
  bool get hasLan      => lanServerIp != null && lanServerIp!.isNotEmpty;
}