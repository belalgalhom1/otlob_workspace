# api.model.CreatePartnerRequestDto

## Load the model package
```dart
import 'package:api/api.dart';
```

## Properties
Name | Type | Description | Notes
------------ | ------------- | ------------- | -------------
**businessName** | **String** |  | 
**firstName** | **String** |  | 
**lastName** | **String** |  | 
**businessType** | **String** | Business vertical / category name | 
**verticalId** | **String** | Optional VendorVertical ID when chosen from active verticals | [optional] 
**branchesCount** | **num** |  | [default to 1]
**roleInBusiness** | [**PartnerBusinessRole**](PartnerBusinessRole.md) |  | 
**hasTradeLicense** | **bool** | Whether the business currently holds a trade license | 
**email** | **String** |  | 
**mobileNumber** | **String** |  | 
**storeLandline** | **String** |  | [optional] 
**whatsappUpdates** | **bool** |  | [optional] [default to false]
**notes** | **String** |  | [optional] 

[[Back to Model list]](../README.md#documentation-for-models) [[Back to API list]](../README.md#documentation-for-api-endpoints) [[Back to README]](../README.md)


