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
**verticalId** | [**JsonObject**](.md) | Optional business type (VendorVertical) ID. When set, the offer appears at the top of that business type screen; when omitted/null, it appears on the Home screen. | [optional] 
**originalPrice** | **num** |  | 
**offerPrice** | **num** |  | 
**sortOrder** | **num** |  | [optional] 
**startDate** | [**DateTime**](DateTime.md) |  | [optional] 
**endDate** | [**DateTime**](DateTime.md) |  | [optional] 

[[Back to Model list]](../README.md#documentation-for-models) [[Back to API list]](../README.md#documentation-for-api-endpoints) [[Back to README]](../README.md)


