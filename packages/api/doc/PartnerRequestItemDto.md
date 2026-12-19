# api.model.PartnerRequestItemDto

## Load the model package
```dart
import 'package:api/api.dart';
```

## Properties
Name | Type | Description | Notes
------------ | ------------- | ------------- | -------------
**id** | **String** |  | 
**userId** | **String** |  | 
**businessName** | **String** |  | 
**firstName** | **String** |  | 
**lastName** | **String** |  | 
**businessType** | **String** |  | 
**verticalId** | **String** |  | [optional] 
**branchesCount** | **num** |  | 
**roleInBusiness** | [**PartnerBusinessRole**](PartnerBusinessRole.md) |  | 
**hasTradeLicense** | **bool** |  | 
**email** | **String** |  | 
**mobileNumber** | **String** |  | 
**storeLandline** | **String** |  | [optional] 
**whatsappUpdates** | **bool** |  | 
**notes** | **String** |  | [optional] 
**status** | [**PartnerRequestStatus**](PartnerRequestStatus.md) |  | 
**adminNotes** | **String** |  | [optional] 
**reviewedById** | **String** |  | [optional] 
**reviewedAt** | [**DateTime**](DateTime.md) |  | [optional] 
**createdAt** | [**DateTime**](DateTime.md) |  | 
**updatedAt** | [**DateTime**](DateTime.md) |  | 
**applicant** | [**PartnerRequestApplicantDto**](PartnerRequestApplicantDto.md) |  | [optional] 
**reviewer** | [**PartnerRequestReviewerDto**](PartnerRequestReviewerDto.md) |  | [optional] 

[[Back to Model list]](../README.md#documentation-for-models) [[Back to API list]](../README.md#documentation-for-api-endpoints) [[Back to README]](../README.md)


