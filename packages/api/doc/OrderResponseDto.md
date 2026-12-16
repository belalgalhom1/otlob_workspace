# api.model.OrderResponseDto

## Load the model package
```dart
import 'package:api/api.dart';
```

## Properties
Name | Type | Description | Notes
------------ | ------------- | ------------- | -------------
**id** | **String** |  | 
**orderNumber** | **String** |  | 
**clientOrderKey** | **String** |  | [optional] 
**type** | [**OrderType**](OrderType.md) |  | 
**customerId** | **String** |  | 
**vendorId** | **String** |  | [optional] 
**vendorBranchId** | **String** |  | [optional] 
**driverId** | **String** |  | [optional] 
**zoneId** | **String** |  | [optional] 
**status** | [**OrderStatus**](OrderStatus.md) |  | 
**revision** | **num** |  | 
**paymentMethod** | [**PaymentMethod**](PaymentMethod.md) |  | 
**paymentStatus** | [**PaymentStatus**](PaymentStatus.md) |  | 
**deliveryAddress** | **String** |  | 
**pickupAddress** | **String** |  | [optional] 
**itemDetails** | **String** |  | [optional] 
**requestedVehicleType** | [**VehicleType**](VehicleType.md) |  | [optional] 
**subtotal** | **num** |  | 
**deliveryFee** | **num** |  | 
**goldSurchargeAmount** | **num** |  | 
**driverBonusFee** | **num** |  | 
**serviceFee** | **num** |  | 
**tax** | **num** |  | 
**discount** | **num** |  | 
**coinsUsed** | **num** |  | 
**coinsEarned** | **num** |  | 
**grandTotal** | **num** |  | 
**upfrontAmount** | **num** |  | 
**specialRequest** | **String** |  | [optional] 
**distanceKm** | **num** |  | [optional] 
**deletedAt** | [**DateTime**](DateTime.md) |  | [optional] 
**createdAt** | [**DateTime**](DateTime.md) |  | 
**updatedAt** | [**DateTime**](DateTime.md) |  | 
**paymentReceiptUrl** | **String** |  | [optional] 
**actualDeliveryTime** | [**DateTime**](DateTime.md) |  | [optional] 
**settledAt** | [**DateTime**](DateTime.md) |  | [optional] 
**settledGoldBonusAmount** | **num** |  | 
**settledGoldPlatformRetainedAmount** | **num** |  | 
**settledBronzeDriverDeduction** | **num** |  | 
**settledBronzeSupervisorDeduction** | **num** |  | 
**settledBronzeDriverDeductionRate** | **num** |  | [optional] 
**settledBronzeSupervisorDeductionRate** | **num** |  | [optional] 
**cancelledByUserId** | **String** |  | [optional] 
**cancelledByRole** | [**Role**](Role.md) |  | [optional] 
**cancelledByName** | **String** |  | [optional] 
**cancelledByNameAr** | **String** |  | [optional] 
**cancelledByAvatar** | **String** |  | [optional] 
**cancelReason** | **String** |  | [optional] 
**cancelledAt** | [**DateTime**](DateTime.md) |  | [optional] 
**driverTransactions** | [**BuiltList&lt;DriverWalletTransaction&gt;**](DriverWalletTransaction.md) |  | [optional] 
**dispatches** | [**BuiltList&lt;OrderDispatch&gt;**](OrderDispatch.md) |  | [optional] 
**items** | [**BuiltList&lt;OrderItem&gt;**](OrderItem.md) |  | [optional] 
**statusEvents** | [**BuiltList&lt;OrderStatusEvent&gt;**](OrderStatusEvent.md) |  | [optional] 
**customer** | [**Customer**](Customer.md) |  | [optional] 
**driver** | [**Driver**](Driver.md) |  | [optional] 
**vendor** | [**Vendor**](Vendor.md) |  | [optional] 
**vendorBranch** | [**VendorBranch**](VendorBranch.md) |  | [optional] 
**zone** | [**Zone**](Zone.md) |  | [optional] 
**supportTickets** | [**BuiltList&lt;SupportTicket&gt;**](SupportTicket.md) |  | [optional] 
**vendorTransactions** | [**BuiltList&lt;VendorWalletTransaction&gt;**](VendorWalletTransaction.md) |  | [optional] 
**reviews** | [**BuiltList&lt;OrderReview&gt;**](OrderReview.md) |  | [optional] 
**vendorFulfillments** | [**BuiltList&lt;OrderVendorFulfillment&gt;**](OrderVendorFulfillment.md) |  | [optional] 
**deliveryGroups** | [**BuiltList&lt;OrderDeliveryGroup&gt;**](OrderDeliveryGroup.md) |  | [optional] 
**fulfillmentSummary** | [**JsonObject**](.md) |  | [optional] 
**cancelledBy** | [**OrderCancelledByDto**](OrderCancelledByDto.md) |  | [optional] 
**isSplit** | **bool** | True when multi-vendor checkout was split into separate independent orders due to distance | [optional] 
**splitOrderCount** | **num** | Total number of independent orders created when checkout was split | [optional] 
**splitOrders** | [**BuiltList&lt;SplitOrderSummaryDto&gt;**](SplitOrderSummaryDto.md) | Summary of all independent orders created when checkout was split due to distance | [optional] 

[[Back to Model list]](../README.md#documentation-for-models) [[Back to API list]](../README.md#documentation-for-api-endpoints) [[Back to README]](../README.md)


