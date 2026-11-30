# api.model.QuickReorderItemDto

## Load the model package
```dart
import 'package:api/api.dart';
```

## Properties
Name | Type | Description | Notes
------------ | ------------- | ------------- | -------------
**key** | **String** | Stable deduplication key for (vendorId, productId, variantId, selectedUnit, optionIds) | 
**productId** | **String** |  | 
**productName** | **String** |  | 
**productNameAr** | [**JsonObject**](.md) |  | [optional] 
**variantId** | [**JsonObject**](.md) |  | [optional] 
**variantName** | [**JsonObject**](.md) |  | [optional] 
**variantNameAr** | [**JsonObject**](.md) |  | [optional] 
**selectedUnit** | **String** |  | 
**optionIds** | **BuiltList&lt;String&gt;** |  | 
**options** | [**BuiltList&lt;QuickReorderOptionDto&gt;**](QuickReorderOptionDto.md) |  | 
**imageUrl** | [**JsonObject**](.md) |  | [optional] 
**unitPrice** | **num** | Current live unit price (EGP), including active offers, strip pricing, and selected option add-ons | 
**originalPrice** | [**JsonObject**](.md) | Original unit price before active offer / comparePrice discount, if discounted | [optional] 
**vendorId** | **String** |  | 
**vendorName** | **String** |  | 
**vendorNameAr** | [**JsonObject**](.md) |  | [optional] 
**vendorLogo** | [**JsonObject**](.md) |  | [optional] 
**vendorStatus** | **String** |  | 
**isVendorOpen** | **bool** |  | 
**orderCount** | **num** | Number of past delivered orders containing this exact item | 
**lastOrderedAt** | **String** | ISO timestamp of the most recent delivered order for this item | 

[[Back to Model list]](../README.md#documentation-for-models) [[Back to API list]](../README.md#documentation-for-api-endpoints) [[Back to README]](../README.md)


