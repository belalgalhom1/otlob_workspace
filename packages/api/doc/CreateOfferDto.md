# api.model.CreateOfferDto

## Load the model package
```dart
import 'package:api/api.dart';
```

## Properties
Name | Type | Description | Notes
------------ | ------------- | ------------- | -------------
**productId** | **String** |  | 
**variantId** | **String** | Optional variant ID. If omitted, applies to product directly or all variants. | [optional] 
**vendorId** | **String** |  | 
**verticalId** | [**JsonObject**](.md) | Legacy single business type (VendorVertical) ID. Prefer showOnHome + verticalIds for multi-place offers. | [optional] 
**showOnHome** | **bool** | Whether this offer appears on the Customer Home Screen (Hot Deals). Can be combined with verticalIds. | [optional] [default to true]
**verticalIds** | **BuiltList&lt;String&gt;** | List of business type (VendorVertical) IDs where this offer should appear (e.g., Restaurants, Pharmacies). Can be combined with showOnHome. | [optional] 
**originalPrice** | **num** |  | 
**offerPrice** | **num** |  | 
**sortOrder** | **num** |  | [optional] 
**startDate** | [**DateTime**](DateTime.md) |  | [optional] 
**endDate** | [**DateTime**](DateTime.md) |  | [optional] 

[[Back to Model list]](../README.md#documentation-for-models) [[Back to API list]](../README.md#documentation-for-api-endpoints) [[Back to README]](../README.md)


