# api.model.AddVendorOrderItemDto

## Load the model package
```dart
import 'package:api/api.dart';
```

## Properties
Name | Type | Description | Notes
------------ | ------------- | ------------- | -------------
**productId** | **String** | Catalog product ID belonging to this vendor | [optional] 
**variantId** | **String** | Variant ID when the catalog product has variants | [optional] 
**optionIds** | **BuiltList&lt;String&gt;** | Selected option IDs for this catalog product | [optional] 
**quantity** | **num** | Quantity of the added/replacement item | [default to 1]
**selectedUnit** | **String** |  | [optional] [default to 'package']
**customName** | **String** | Custom item name when adding an unlisted item | [optional] 
**customPrice** | **num** | Custom integer unit price in EGP (required for unlisted items; optional override for catalog items) | [optional] 
**specialRequest** | **String** |  | [optional] 

[[Back to Model list]](../README.md#documentation-for-models) [[Back to API list]](../README.md#documentation-for-api-endpoints) [[Back to README]](../README.md)


