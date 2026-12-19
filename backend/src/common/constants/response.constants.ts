export const CommonErrors = {
  VALIDATION_ERROR: 'common.error.validation',
  SERVER_ERROR: 'common.error.server_error',
  UNKNOWN_ERROR: 'common.error.unknown',
  FORBIDDEN: 'common.error.forbidden',
  UNAUTHORIZED: 'common.error.unauthorized',
  TOO_MANY_REQUESTS: 'common.error.too_many_requests',
  FILE_REQUIRED: 'common.error.file_required',
  RESOURCE_ALREADY_EXISTS: 'common.error.resource_already_exists',
  RESOURCE_NOT_FOUND: 'common.error.resource_not_found',
  DATABASE_ERROR: 'common.error.database_error',
};

export const CommonSuccess = {
  OPERATION_SUCCESS: 'common.success.operation',
  RESOURCE_CREATED: 'common.success.resource_created',
  RESOURCE_UPDATED: 'common.success.resource_updated',
  RESOURCE_DELETED: 'common.success.resource_deleted',
};

export const ValidationErrors = {
  EMAIL_REQUIRED: 'validation.error.email_required',
  EMAIL_INVALID: 'validation.error.email_invalid',
  PASSWORD_REQUIRED: 'validation.error.password_required',
  PASSWORD_WEAK: 'validation.error.password_weak',
  NAME_REQUIRED: 'validation.error.name_required',
  PHONE_INVALID: 'validation.error.phone_invalid',
  PHONE_REQUIRED: 'validation.error.phone_required',
  CONTACT_REQUIRED: 'validation.error.contact_required',
  CODE_REQUIRED: 'validation.error.code_required',
  METHOD_INVALID: 'validation.error.method_invalid',
};

export const AppErrors = {
  MISSING_HEADER: 'app.error.missing_header',
  UNSUPPORTED_CLIENT: 'app.error.unsupported_client',
};

export const PlatformSettingErrors = {
  NOT_FOUND: 'platform_settings.error.not_found',
  CONCURRENT_CREATION_FAILED:
    'platform_settings.error.concurrent_creation_failed',
};

export const ConfigErrors = {
  MISSING_ENV: 'config.error.missing_env',
};

export const SocketErrors = {
  MISSING_ADAPTER: 'socket.error.missing_adapter',
};

export const AuthErrors = {
  USER_EXISTS: 'auth.error.user_exists',
  INVALID_CREDENTIALS: 'auth.error.invalid_credentials',
  UNVERIFIED: 'auth.error.unverified',
  BANNED: 'auth.error.banned',
  USER_NOT_FOUND: 'auth.error.user_not_found',
  OTP_INVALID: 'auth.error.otp_invalid',
  OTP_EXPIRED: 'auth.error.otp_expired',
  SESSION_EXPIRED: 'auth.error.session_expired',
  SESSION_COMPROMISED: 'auth.error.session_compromised',
  MISSING_HEADER: 'auth.error.missing_header',
  ONLY_CUSTOMER_REGISTRATION: 'auth.error.only_customer_registration',
  TOO_MANY_FAILED_OTP: 'auth.error.too_many_failed_otp',
  SOCIAL_LOGIN_REQUIRED: 'auth.error.social_login_required',
  INVALID_GOOGLE_TOKEN: 'auth.error.invalid_google_token',
  INVALID_APPLE_TOKEN: 'auth.error.invalid_apple_token',
  UNSUPPORTED_SOCIAL_PROVIDER: 'auth.error.unsupported_social_provider',
  SOCIAL_ACCOUNT_VERIFICATION_FAILED:
    'auth.error.social_account_verification_failed',
  ONLY_DRIVERS_APP_ALLOWED: 'auth.error.only_drivers_app_allowed',
  ONLY_VENDOR_APP_ALLOWED: 'auth.error.only_vendor_app_allowed',
  CANNOT_LOGOUT_ON_DELIVERY: 'auth.error.cannot_logout_on_delivery',
  NO_PAYLOAD_FOUND: 'auth.error.no_payload_found',
  SOCIAL_EMAIL_NOT_VERIFIED: 'auth.error.social_email_not_verified',
  SOCIAL_ACCOUNT_TAKEN: 'auth.error.social_account_taken',
  SOCIAL_PROVIDER_ALREADY_LINKED: 'auth.error.social_provider_already_linked',
  SOCIAL_PROVIDER_NOT_LINKED: 'auth.error.social_provider_not_linked',
  CANNOT_UNLINK_LAST_METHOD: 'auth.error.cannot_unlink_last_method',
  APP_REQUIRED: 'auth.error.app_required',
  APP_INVALID: 'auth.error.app_invalid',
  VENDOR_INVITE_NOT_FOUND: 'auth.error.vendor_invite_not_found',
  VENDOR_ACCOUNT_ALREADY_ACTIVE: 'auth.error.vendor_account_already_active',
};

export const UserErrors = {
  USER_NOT_FOUND: 'user.error.user_not_found',
  EMAIL_ALREADY_EXISTS: 'user.error.email_already_exists',
  EMAIL_SAME_AS_OLD: 'user.error.email_same_as_old',
  PHONE_ALREADY_EXISTS: 'user.error.phone_already_exists',
  PROFILE_UPDATE_FAILED: 'user.error.profile_update_failed',
  AVATAR_UPLOAD_FAILED: 'user.error.avatar_upload_failed',
  INVALID_PASSWORD: 'user.error.invalid_password',
  PASSWORD_SAME_AS_OLD: 'user.error.password_same_as_old',
  PASSWORD_NOT_SET: 'user.error.password_not_set',
  PASSWORD_ALREADY_SET: 'user.error.password_already_set',
  EMAIL_REQUIRED_FIRST: 'user.error.email_required_first',
  EMAIL_CHANGE_VERIFICATION_REQUIRED:
    'user.error.email_change_verification_required',
  EMAIL_CHANGE_NOT_PENDING: 'user.error.email_change_not_pending',
  NOTIFICATION_SETTINGS_NOT_FOUND: 'user.error.notification_settings_not_found',
  ACCOUNT_DELETION_FAILED: 'user.error.account_deletion_failed',
  ONLY_DRIVERS_ALLOWED: 'user.error.only_drivers_allowed',
  ONLY_DRIVER_CREATION_ALLOWED: 'user.error.only_driver_creation_allowed',
  ONLY_DRIVER_ROLE_ALLOWED: 'user.error.only_driver_role_allowed',
  CANNOT_BAN_SUPER_ADMIN: 'user.error.cannot_ban_super_admin',
  CANNOT_DELETE_SUPER_ADMIN: 'user.error.cannot_delete_super_admin',
  CANNOT_CREATE_SUPER_ADMIN: 'user.error.cannot_create_super_admin',
  CANNOT_MODIFY_SUPER_ADMIN: 'user.error.cannot_modify_super_admin',
  LAST_OWNER_OF_VENDOR: 'user.error.last_owner_of_vendor',
};

export const ChatErrors = {
  CONVERSATION_NOT_FOUND: 'chat.error.conversation_not_found',
  NOT_A_PARTICIPANT: 'chat.error.not_a_participant',
  CONVERSATION_CLOSED: 'chat.error.conversation_closed',
  CONVERSATION_NOT_OPEN: 'chat.error.conversation_not_open',
  MESSAGE_NOT_FOUND: 'chat.error.message_not_found',
  NOT_MESSAGE_SENDER: 'chat.error.not_message_sender',
  TEXT_REQUIRED: 'chat.error.text_required',
  MEDIA_URL_REQUIRED: 'chat.error.media_url_required',
  ORDER_NOT_FOUND: 'chat.error.order_not_found',
  VENDOR_NOT_FOUND: 'chat.error.vendor_not_found',
  NOT_SUPPORT_AGENT: 'chat.error.not_support_agent',
  INVALID_MESSAGE_ID: 'chat.error.invalid_message_id',
  NOT_AUTHORIZED: 'chat.error.not_authorized',
  CANNOT_SEND_SYSTEM_MESSAGE: 'chat.error.cannot_send_system_message',
  CANNOT_DELETE_SYSTEM_MESSAGE: 'chat.error.cannot_delete_system_message',
  LOCATION_REQUIRED: 'chat.error.location_required',
  REPLY_TO_NOT_FOUND: 'chat.error.reply_to_not_found',
  REPLY_TO_DELETED: 'chat.error.reply_to_deleted',
  USER_NOT_FOUND: 'chat.error.user_not_found',
  ONLY_TEXT_CAN_BE_EDITED: 'chat.error.only_text_can_be_edited',
};

export const ChatMediaErrors = {
  UNSUPPORTED_TYPE: 'chat.media.error.unsupported_type',
  EXTENSION_MISMATCH: 'chat.media.error.extension_mismatch',
  FILE_TOO_LARGE: 'chat.media.error.file_too_large',
  NO_FILE: 'chat.media.error.no_file',
};

export const StorageErrors = {
  INVALID_TARGET_FOLDER: 'storage.error.invalid_target_folder',
  INVALID_IMAGE_CONTENT: 'storage.error.invalid_image_content',
  UNSUPPORTED_FILE_TYPE: 'storage.error.unsupported_file_type',
  SERVICE_UNAVAILABLE: 'storage.error.service_unavailable',
};

export const NotificationErrors = {
  NOT_FOUND: 'notification.error.not_found',
};

export const CustomerErrors = {
  CUSTOMER_NOT_FOUND: 'customer.error.not_found',
  ADDRESS_NOT_FOUND: 'customer.error.address_not_found',
  OUT_OF_DELIVERY_ZONES: 'customer.error.out_of_delivery_zones',
  FAVORITE_VENDOR_NOT_FOUND: 'customer.error.favorite_vendor_not_found',
  FAVORITE_PRODUCT_NOT_FOUND: 'customer.error.favorite_product_not_found',
  CANNOT_ORDER: 'customer.error.cannot_order',
  INSUFFICIENT_COIN_BALANCE: 'customer.error.insufficient_coin_balance',
  MINIMUM_COINS_REQUIRED: 'customer.error.minimum_coins_required',
  PROFILE_NOT_FOUND: 'customer.error.profile_not_found',
};

export const TicketErrors = {
  NOT_FOUND: 'ticket.error.not_found',
  CANNOT_CREATE: 'ticket.error.cannot_create',
  CANNOT_VIEW: 'ticket.error.cannot_view',
  CANNOT_UPDATE: 'ticket.error.cannot_update',
  CANNOT_DELETE: 'ticket.error.cannot_delete',
  ASSIGNEE_MUST_BE_ADMIN: 'ticket.error.assignee_must_be_admin',
  ORDER_NOT_FOUND: 'ticket.error.order_not_found',
  VENDOR_NOT_FOUND: 'ticket.error.vendor_not_found',
  ACTIVE_TICKET_EXISTS: 'ticket.error.active_ticket_exists',
};

export const LegalDocumentErrors = {
  NOT_FOUND: 'legal_document.error.not_found',
  ACTIVE_NOT_FOUND: 'legal_document.error.active_not_found',
  VERSION_ALREADY_EXISTS: 'legal_document.error.version_already_exists',
  CANNOT_DELETE_ACTIVE: 'legal_document.error.cannot_delete_active',
};

export const ZoneErrors = {
  NOT_FOUND: 'zone.error.not_found',
  INVALID_BOUNDARY: 'zone.error.invalid_boundary_polygon',
  INVALID_LOCATION_FOR_ZONE: 'zone.error.invalid_location_for_zone',
  OVERLAPPING_ZONE: 'zone.error.overlapping_zone',
  INVALID_POLYGON: 'zone.error.invalid_polygon_coordinates',
  ZONE_HAS_BRANCHES: 'zone.error.zone_has_branches',
};

export const VendorVerticalErrors = {
  NOT_FOUND: 'vendor_vertical.error.not_found',
  SLUG_TAKEN: 'vendor_vertical.error.slug_taken',
  IN_USE_BY_VENDORS: 'vendor_vertical.error.in_use_by_vendors',
  INVALID_SLUG: 'vendor_vertical.error.invalid_slug',
};

export const VendorErrors = {
  NOT_FOUND: 'vendor.error.not_found',
  SLUG_TAKEN: 'vendor.error.slug_taken',
  LOGO_UPLOAD_FAILED: 'vendor.error.logo_upload_failed',
  UNABLE_TO_GENERATE_SLUG: 'vendor.error.unable_to_generate_slug',
  CANNOT_MODIFY_GLOBAL_SETTINGS: 'vendor.error.cannot_modify_global_settings',
  CANNOT_MODIFY_GLOBAL_STATUS: 'vendor.error.cannot_modify_global_status',
  CANNOT_MODIFY_GLOBAL_LOGO: 'vendor.error.cannot_modify_global_logo',
  CANNOT_MODIFY_GLOBAL_COVER: 'vendor.error.cannot_modify_global_cover',
  VENDOR_SUSPENDED: 'vendor.error.suspended',
};

export const VendorMemberErrors = {
  NOT_FOUND: 'vendor_member.error.not_found',
  ALREADY_MEMBER: 'vendor_member.error.already_member',
  USER_NOT_FOUND: 'vendor_member.error.user_not_found',
  CANNOT_REMOVE_SELF: 'vendor_member.error.cannot_remove_self',
  OWNER_REQUIRED: 'vendor_member.error.owner_required',
  NOT_A_MEMBER: 'vendor_member.error.not_a_member',
  BRANCH_NOT_FOUND: 'vendor_member.error.branch_not_found',
  INSUFFICIENT_PERMISSIONS: 'vendor_member.error.insufficient_permissions',
};

export const VendorBranchErrors = {
  NOT_FOUND: 'vendor_branch.error.not_found',
  CANNOT_CREATE_BRANCH: 'vendor_branch.error.cannot_create_branch',
  NOT_ASSIGNED_BRANCH: 'vendor_branch.error.not_assigned_branch',
};

export const MenuCategoryErrors = {
  NOT_FOUND: 'menu_category.error.not_found',
  BELONGS_TO_OTHER_VENDOR: 'menu_category.error.belongs_to_other_vendor',
  BRANCH_IDS_MUST_BE_EMPTY_FOR_ALL:
    'menu_category.error.branch_ids_must_be_empty_for_all',
  AT_LEAST_ONE_BRANCH_REQUIRED:
    'menu_category.error.at_least_one_branch_required',
  BRANCHES_DO_NOT_BELONG_TO_VENDOR:
    'menu_category.error.branches_do_not_belong_to_vendor',
  BRANCH_DOES_NOT_BELONG_TO_VENDOR:
    'menu_category.error.branch_does_not_belong_to_vendor',
};

export const ProductErrors = {
  NOT_FOUND: 'product.error.not_found',
  VARIANT_NOT_FOUND: 'product.error.variant_not_found',
  OPTION_GROUP_NOT_FOUND: 'product.error.option_group_not_found',
  OPTION_NOT_FOUND: 'product.error.option_not_found',
  SKU_TAKEN: 'product.error.sku_taken',
  PRICE_REQUIRED: 'product.error.base_price_required_without_variants',
  CATEGORY_NOT_FOUND: 'product.error.category_not_found',
  IMAGE_UPLOAD_FAILED: 'product.error.image_upload_failed',
  CONCURRENT_MODIFICATION: 'product.error.concurrent_modification',
  BRANCHES_REQUIRED: 'product.error.branches_required',
  BRANCH_NOT_IN_VENDOR: 'product.error.branch_not_in_vendor',
  BRANCH_AVAILABILITY_INVALID: 'product.error.branch_availability_invalid',
  INVALID_OPTION_GROUP_RANGE: 'product.error.invalid_option_group_range',
  STRIP_PRICE_TOO_LOW: 'product.error.strip_price_too_low',
};

export const DriverErrors = {
  PROFILE_EXISTS: 'driver.error.profile_exists',
  PROFILE_NOT_FOUND: 'driver.error.profile_not_found',
  ACCOUNT_SUSPENDED: 'driver.error.account_suspended',
  NOT_APPROVED: 'driver.error.not_approved',
  END_TIME_BEFORE_START: 'driver.error.end_time_before_start',
  SHIFT_OVERLAPS: 'driver.error.shift_overlaps',
  SHIFT_NOT_FOUND: 'driver.error.shift_not_found',
  SHIFT_NOT_SCHEDULED: 'driver.error.shift_not_scheduled',
  SHIFT_NOT_ACTIVE: 'driver.error.shift_not_active',
  CANNOT_END_WHILE_ON_DELIVERY: 'driver.error.cannot_end_while_on_delivery',
  ACTIVE_SHIFT_EXISTS: 'driver.error.active_shift_exists',
  SHIFT_POOL_NOT_FOUND: 'driver.error.shift_pool_not_found',
  SHIFT_POOL_FULL: 'driver.error.shift_pool_full',
  SHIFT_POOL_NOT_FULL: 'driver.error.shift_pool_not_full',
  ALREADY_ASSIGNED_TO_POOL: 'driver.error.already_assigned_to_pool',
  SHIFTS_DISABLED: 'driver.error.shifts_disabled',
  INVALID_WEEKLY_SHIFTS: 'driver.error.invalid_weekly_shifts',
  SHIFT_POOL_MISSING: 'driver.error.shift_pool_missing',
  SHIFTS_MUST_SPAN_6_DAYS: 'driver.error.shifts_must_span_6_days',
  CANNOT_TAKE_THURSDAY_OFF: 'driver.error.cannot_take_thursday_off',
  CANNOT_TAKE_FRIDAY_OFF: 'driver.error.cannot_take_friday_off',
  OVERLAPPING_SHIFT: 'driver.error.overlapping_shift',
  NOT_YOUR_SHIFT: 'driver.error.not_your_shift',
  ONLY_SCHEDULED_SWAP: 'driver.error.only_scheduled_swap',
  SWAP_TOO_CLOSE: 'driver.error.swap_too_close',
  ALREADY_ON_SWAP_BOARD: 'driver.error.already_on_swap_board',
  SWAP_NOT_AVAILABLE: 'driver.error.swap_not_available',
  CANNOT_ACCEPT_OWN_SWAP: 'driver.error.cannot_accept_own_swap',
  VEHICLE_MISMATCH: 'driver.error.vehicle_mismatch',
  INVALID_START_END_DATE: 'driver.error.invalid_start_end_date',
  CANNOT_GO_OFFLINE_ON_DELIVERY: 'driver.error.cannot_go_offline_on_delivery',
  BREAK_USE_ENDPOINTS: 'driver.error.break_use_endpoints',
  ALREADY_ON_BREAK: 'driver.error.already_on_break',
  NOT_ON_BREAK: 'driver.error.not_on_break',
  CANNOT_BREAK_ON_DELIVERY: 'driver.error.cannot_break_on_delivery',
  CANNOT_BREAK_WITH_PENDING_DISPATCH:
    'driver.error.cannot_break_with_pending_dispatch',
  CANNOT_ACCEPT_ON_BREAK: 'driver.error.cannot_accept_on_break',
  CANNOT_ASSIGN_ON_BREAK: 'driver.error.cannot_assign_on_break',
  BREAK_LIMIT_REACHED: 'driver.error.break_limit_reached',
  BREAK_MINUTES_EXHAUSTED: 'driver.error.break_minutes_exhausted',
  BREAKS_DISABLED: 'driver.error.breaks_disabled',
  STATUS_MANAGED_BY_SHIFT: 'driver.error.status_managed_by_shift',
  NOT_IN_SHIFT_ZONE: 'driver.error.not_in_shift_zone',
  START_PHOTO_REQUIRED: 'driver.error.start_photo_required',
  MOBILE_WALLET_REQUIRED: 'driver.error.mobile_wallet_required',
  SHIFT_TOO_EARLY: 'driver.error.shift_too_early',
  SHIFT_ALREADY_ENDED: 'driver.error.shift_already_ended',
  BREAK_NOT_PENDING: 'driver.error.break_not_pending',
  BREAK_NOT_FOUND: 'driver.error.break_not_found',
  CANNOT_REMOVE_HISTORICAL_SHIFT: 'driver.error.cannot_remove_historical_shift',
  CANNOT_LEAVE_STARTED_SHIFT: 'driver.error.cannot_leave_started_shift',
  CANNOT_DELETE_ACTIVE_SHIFT: 'driver.error.cannot_delete_active_shift',
  CANNOT_DELETE_POOL_WITH_ASSIGNED_DRIVERS:
    'driver.error.cannot_delete_pool_with_assigned_drivers',
  // Extra-driver assistance
  ASSIST_REQUEST_NOT_FOUND: 'driver.error.assist_request_not_found',
  ASSIST_REQUEST_NOT_PENDING: 'driver.error.assist_request_not_pending',
  ASSIST_REQUEST_ALREADY_OPEN: 'driver.error.assist_request_already_open',
  ASSIST_NOT_ON_THIS_DELIVERY: 'driver.error.assist_not_on_this_delivery',
  ASSIST_DELIVERY_NOT_ASSIGNED: 'driver.error.assist_delivery_not_assigned',
  ASSIST_DELIVERY_ALREADY_STARTED:
    'driver.error.assist_delivery_already_started',
  ASSIST_DRIVER_NOT_ELIGIBLE: 'driver.error.assist_driver_not_eligible',
  ASSIST_DRIVER_ALREADY_ASSIGNED: 'driver.error.assist_driver_already_assigned',
  ASSIST_REASON_REQUIRED: 'driver.error.assist_reason_required',
  SHIFT_POOL_IDS_MUST_BE_UNIQUE: 'driver.error.shift_pool_ids_must_be_unique',
  INVALID_LOCATION: 'driver.error.invalid_location',
  RANK_EVALUATION_ALREADY_EXISTS:
    'driver.error.rank_evaluation_already_exists',
  RANK_EVALUATION_NOT_FOUND: 'driver.error.rank_evaluation_not_found',
  RANK_EVALUATION_NOT_FAILED: 'driver.error.rank_evaluation_not_failed',
  RANK_OVERRIDE_REASON_REQUIRED:
    'driver.error.rank_override_reason_required',
  RANK_TIER_UNCHANGED: 'driver.error.rank_tier_unchanged',
  RESPONSIBLE_DRIVER_REQUIRED: 'driver.error.responsible_driver_required',
  DELIVERY_INCIDENT_NOT_FOUND: 'driver.error.delivery_incident_not_found',
  INVALID_EVAL_TIME: 'driver.error.invalid_eval_time',
  INVALID_RANKING_THRESHOLDS: 'driver.error.invalid_ranking_thresholds',
  CANNOT_CANCEL_ASSIGNED_SHIFT: 'driver.error.cannot_cancel_assigned_shift',
  INVALID_STATUS: 'driver.error.invalid_status',
};

export const DriverManagerErrors = {
  NOT_FOUND: 'driver_manager.error.not_found',
  NO_BALANCE_TO_SETTLE: 'driver_manager.error.no_balance_to_settle',
  INVALID_PAYOUT_AMOUNT: 'driver_manager.error.invalid_payout_amount',
  INSUFFICIENT_BALANCE: 'driver_manager.error.insufficient_balance',
};

export const OrderErrors = {
  NOT_FOUND: 'order.error.not_found',
  VENDOR_NOT_ACCEPTING: 'order.error.vendor_not_accepting',
  NO_OPEN_BRANCH: 'order.error.no_open_branch',
  NOT_AUTHORIZED_VENDOR: 'order.error.not_authorized_vendor',
  NOT_AUTHORIZED_VIEW: 'order.error.not_authorized_view',
  NOT_MEMBER_OF_VENDOR: 'order.error.not_member_of_vendor',
  DISPATCH_NOT_FOUND: 'order.error.dispatch_not_found',
  DISPATCH_NOT_PENDING: 'order.error.dispatch_not_pending',
  DISPATCH_EXPIRED: 'order.error.dispatch_expired',
  ORDER_NOT_LOOKING_FOR_DRIVER: 'order.error.order_not_looking_for_driver',
  NOT_ASSIGNED_TO_ORDER: 'order.error.not_assigned_to_order',
  CANNOT_ASSIGN_SUSPENDED_DRIVER: 'order.error.cannot_assign_suspended_driver',
  OUTSIDE_SERVICE_ZONES: 'order.error.outside_service_zones',
  PICKUP_PHOTO_REQUIRED: 'order.error.pickup_photo_required',
  DELIVERY_PHOTO_REQUIRED: 'order.error.delivery_photo_required',
  RIDES_MUST_USE_CAR: 'order.error.rides_must_use_car',
  VEHICLE_TYPE_DISABLED: 'order.error.vehicle_type_disabled',
  VEHICLE_TYPE_NOT_ALLOWED_FOR_SERVICE:
    'order.error.vehicle_type_not_allowed_for_service',
  DRIVER_VEHICLE_NOT_ELIGIBLE: 'order.error.driver_vehicle_not_eligible',
  STANDARD_ORDER_VEHICLE_NOT_ELIGIBLE:
    'order.error.standard_order_vehicle_not_eligible',
  INVALID_TRANSITION: 'order.error.invalid_transition',
  VENDOR_MUST_CONFIRM_PICKUP: 'order.error.vendor_must_confirm_pickup',
  NO_DRIVERS_AVAILABLE: 'order.error.no_drivers_available',
  CANNOT_CANCEL_ORDER: 'order.error.cannot_cancel_order',
  ALREADY_ASSIGNED_OR_CANCELLED: 'order.error.already_assigned_or_cancelled',
  INSERT_FAILED: 'order.error.insert_failed',
  NOT_MOBILE_WALLET: 'order.error.not_mobile_wallet',
  NOT_AWAITING_PAYMENT: 'order.error.not_awaiting_payment',
  PAYMENT_RECEIPT_REQUIRED: 'order.error.payment_receipt_required',
  NOT_ASSIGNED_TO_BRANCH: 'order.error.not_assigned_to_branch',
  INVALID_OFFER_MESSAGE: 'order.error.invalid_offer_message',
  PRODUCT_ID_REQUIRED: 'order.error.product_id_required',
  VARIANT_SELECTION_REQUIRED: 'order.error.variant_selection_required',
  INVALID_PRODUCT_MESSAGE: 'order.error.invalid_product_message',
  MAX_ACTIVE_ORDERS_REACHED: 'order.error.max_active_orders_reached',
  CONCURRENT_MODIFICATION: 'order.error.concurrent_modification',
  CONCURRENT_STATE_CHANGE: 'order.error.concurrent_state_change',
  MIN_ORDER_AMOUNT_NOT_MET: 'order.error.min_order_amount_not_met',
  BICYCLE_DISTANCE_EXCEEDED: 'order.error.bicycle_distance_exceeded',
  CANNOT_FORCE_ASSIGN_DRIVER: 'order.error.cannot_force_assign_driver',
  DRIVER_ALREADY_ON_ORDER: 'order.error.driver_already_on_order',
  CANNOT_CANCEL_PREPARATION_STARTED:
    'order.error.cannot_cancel_preparation_started',
  DRIVERS_CANNOT_CANCEL: 'order.error.drivers_cannot_cancel',
  INSUFFICIENT_STOCK: 'order.error.insufficient_stock',
  INVALID_AMOUNT: 'order.error.invalid_amount',
  CANNOT_RETRY_ORDER: 'order.error.cannot_retry_order',
  // Multi-vendor checkout / vendor portions
  FULFILLMENT_NOT_FOUND: 'order.error.fulfillment_not_found',
  FULFILLMENT_ALREADY_DECIDED: 'order.error.fulfillment_already_decided',
  REJECTION_REASON_REQUIRED: 'order.error.rejection_reason_required',
  MULTI_VENDOR_NOT_ALLOWED: 'order.error.multi_vendor_not_allowed',
  MULTI_VENDOR_LIMIT_EXCEEDED: 'order.error.multi_vendor_limit_exceeded',
  EMPTY_CART_FOR_VENDOR: 'order.error.empty_cart_for_vendor',
  NO_DELIVERY_GROUPS: 'order.error.no_delivery_groups',
  PRODUCT_NOT_AVAILABLE_AT_BRANCH:
    'order.error.product_not_available_at_branch',
  FULFILLMENT_STOP_NOT_FOUND: 'order.error.fulfillment_stop_not_found',
  PORTION_NOT_READY_FOR_PICKUP: 'order.error.portion_not_ready_for_pickup',
  STOPS_NOT_ALL_COLLECTED: 'order.error.stops_not_all_collected',
  PORTIONS_NOT_ALL_COLLECTED: 'order.error.portions_not_all_collected',
  PICKUP_STOP_ALREADY_COLLECTED: 'order.error.pickup_stop_already_collected',
  EARLIER_PICKUP_STOP_REQUIRED: 'order.error.earlier_pickup_stop_required',
  ORDER_ITEMS_NOT_EDITABLE: 'order.error.items_not_editable',
  ORDER_ITEM_NOT_FOUND: 'order.error.item_not_found',
  NO_ITEM_CHANGES_SPECIFIED: 'order.error.no_item_changes_specified',
  CANNOT_REMOVE_ALL_ORDER_ITEMS: 'order.error.cannot_remove_all_order_items',
  CANNOT_INCREASE_PREPAID_ORDER_TOTAL:
    'order.error.cannot_increase_prepaid_order_total',
};

export const CartErrors = {
  NOT_ENOUGH_STOCK: 'cart.error.not_enough_stock',
  IS_EMPTY: 'cart.error.is_empty',
  NOT_FOUND: 'cart.error.not_found',
  ITEM_NOT_FOUND: 'cart.error.item_not_found',
  INVALID_OPTION: 'cart.error.invalid_option',
  PRODUCT_UNAVAILABLE: 'cart.error.product_unavailable',
  VARIANT_UNAVAILABLE: 'cart.error.variant_unavailable',
  REQUIRED_OPTION_MISSING: 'cart.error.required_option_missing',
  TOO_MANY_OPTIONS: 'cart.error.too_many_options',
  OFFER_ALREADY_REDEEMED: 'cart.error.offer_already_redeemed',
  OFFER_QUANTITY_EXCEEDED: 'cart.error.offer_quantity_exceeded',
};

export const PromotionErrors = {
  NOT_FOUND: 'promotion.error.not_found',
};

export const AuditLogErrors = {
  VENDOR_MEMBER_NO_VENDOR: 'audit_log.error.vendor_member_no_vendor',
  ROLE_NOT_AUTHORIZED: 'audit_log.error.role_not_authorized',
  ADMIN_REQUIRES_PERMISSION: 'audit_log.error.admin_requires_permission',
};

export const WalletErrors = {
  REQUEST_ALREADY_PROCESSED: 'wallet.error.request_already_processed',
  PLATFORM_WALLET_NOT_FOUND: 'wallet.error.platform_wallet_not_found',
  PLATFORM_WALLET_NOT_FOUND_OR_INACTIVE:
    'wallet.error.platform_wallet_not_found_or_inactive',
  REQUEST_NOT_FOUND: 'wallet.error.request_not_found',
  DUPLICATE_PENDING_REQUEST: 'wallet.error.duplicate_pending_request',
  VENDOR_NOT_FOUND: 'wallet.error.vendor_not_found',
  DRIVER_NOT_FOUND: 'wallet.error.driver_not_found',
  INVALID_TRANSACTION_TYPE: 'wallet.error.invalid_transaction_type',
  NEGATIVE_BALANCE_EXCEEDED: 'wallet.error.negative_balance_exceeded',
  PENALTY_MUST_BE_POSITIVE: 'wallet.error.penalty_must_be_positive',
};

export const PushNotificationErrors = {
  MISSING_CREDENTIALS: 'push.error.missing_credentials',
  ALL_BATCHES_FAILED: 'push.error.all_batches_failed',
};

export const DispatchErrors = {
  NO_NEARBY_DRIVERS: 'dispatch.error.no_nearby_drivers',
  DISPATCH_ALREADY_ACTIVE: 'dispatch.error.already_active',
  MAX_ATTEMPTS_REACHED: 'dispatch.error.max_attempts_reached',
  DRIVER_NOT_IN_CANDIDATES: 'dispatch.error.driver_not_in_candidates',
  DISPATCH_EXPIRED: 'dispatch.error.expired',
};

export const PlatformSettingsErrors = {
  NOT_FOUND: 'platform_settings.error.not_found',
  UPDATE_FAILED: 'platform_settings.error.update_failed',
  UNKNOWN_VEHICLE_TYPE: 'platform_settings.error.unknown_vehicle_type',
  INVALID_SEARCH_RADIUS_RANGE:
    'platform_settings.error.invalid_search_radius_range',
};

export const ReviewErrors = {
  NOT_DELIVERED: 'review.error.not_delivered',
  ALREADY_RATED: 'review.error.already_rated',
  RATING_REQUIRED: 'review.error.rating_required',
};

export const PartnerRequestErrors = {
  NOT_FOUND: 'partner_request.error.not_found',
  ALREADY_PENDING: 'partner_request.error.already_pending',
  INVALID_VERTICAL: 'partner_request.error.invalid_vertical',
};
