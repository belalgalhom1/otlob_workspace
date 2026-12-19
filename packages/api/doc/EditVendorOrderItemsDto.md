# api.model.EditVendorOrderItemsDto

## Load the model package
```dart
import 'package:api/api.dart';
```

## Properties
Name | Type | Description | Notes
------------ | ------------- | ------------- | -------------
**updateItems** | [**BuiltList&lt;UpdateOrderItemQuantityDto&gt;**](UpdateOrderItemQuantityDto.md) | Existing items whose quantities should be updated | [optional] 
**removeItemIds** | **BuiltList&lt;String&gt;** | Existing OrderItem IDs to mark unavailable/remove | [optional] 
**replaceItems** | [**BuiltList&lt;ReplaceVendorOrderItemDto&gt;**](ReplaceVendorOrderItemDto.md) | Existing items to replace with substitute items | [optional] 
**addItems** | [**BuiltList&lt;AddVendorOrderItemDto&gt;**](AddVendorOrderItemDto.md) | New items to add to this vendor portion | [optional] 
**note** | **String** | Optional message/note explaining the modification to the customer | [optional] 
**notifyInChat** | **bool** | Whether to post an automatic change summary in the order chat | [optional] [default to true]

[[Back to Model list]](../README.md#documentation-for-models) [[Back to API list]](../README.md#documentation-for-api-endpoints) [[Back to README]](../README.md)


