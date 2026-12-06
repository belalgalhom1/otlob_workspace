# api.model.UpdateOfferDto

## Load the model package
```dart
import 'package:api/api.dart';
```

## Properties
Name | Type | Description | Notes
------------ | ------------- | ------------- | -------------
**variantId** | **String** | Optional variant ID | [optional] 
**verticalId** | [**JsonObject**](.md) | Legacy single business type (VendorVertical) ID. Prefer showOnHome + verticalIds for multi-place offers. | [optional] 
**showOnHome** | **bool** | Whether this offer appears on the Customer Home Screen (Hot Deals). Can be combined with verticalIds. | [optional] 
**verticalIds** | **BuiltList&lt;String&gt;** | Full list of business type (VendorVertical) IDs where this offer should appear. Replaces existing vertical placements. | [optional] 
**originalPrice** | **num** |  | [optional] 
**offerPrice** | **num** |  | [optional] 
**isActive** | **bool** |  | [optional] 
**sortOrder** | **num** |  | [optional] 
**startDate** | [**DateTime**](DateTime.md) |  | [optional] 
**endDate** | [**DateTime**](DateTime.md) |  | [optional] 

[[Back to Model list]](../README.md#documentation-for-models) [[Back to API list]](../README.md#documentation-for-api-endpoints) [[Back to README]](../README.md)


