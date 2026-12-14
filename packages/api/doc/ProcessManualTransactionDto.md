# api.model.ProcessManualTransactionDto

## Load the model package
```dart
import 'package:api/api.dart';
```

## Properties
Name | Type | Description | Notes
------------ | ------------- | ------------- | -------------
**amount** | **num** | Positive or negative amount (supports piasters/decimals up to 2 places) | 
**type** | **String** | Type of transaction | 
**description** | **String** |  | [optional] 
**note** | **String** | Driver-facing note for manual wallet adjustments | [optional] 
**referenceId** | **String** |  | [optional] 
**idempotencyKey** | **String** |  | [optional] 

[[Back to Model list]](../README.md#documentation-for-models) [[Back to API list]](../README.md#documentation-for-api-endpoints) [[Back to README]](../README.md)


