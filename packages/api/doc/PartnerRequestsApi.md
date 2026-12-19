# api.api.PartnerRequestsApi

## Load the API package
```dart
import 'package:api/api.dart';
```

All URIs are relative to *http://localhost*

Method | HTTP request | Description
------------- | ------------- | -------------
[**partnerRequestsControllerCreate**](PartnerRequestsApi.md#partnerrequestscontrollercreate) | **POST** /partner-requests | Submit a Register as a Partner request (auto-notifies all Super Admins)
[**partnerRequestsControllerFindAll**](PartnerRequestsApi.md#partnerrequestscontrollerfindall) | **GET** /partner-requests | [Super Admin] List all partner registration requests
[**partnerRequestsControllerFindOne**](PartnerRequestsApi.md#partnerrequestscontrollerfindone) | **GET** /partner-requests/{id} | [Super Admin] Get details of a partner registration request
[**partnerRequestsControllerListMine**](PartnerRequestsApi.md#partnerrequestscontrollerlistmine) | **GET** /partner-requests/me | List my submitted partner registration requests
[**partnerRequestsControllerUpdateStatus**](PartnerRequestsApi.md#partnerrequestscontrollerupdatestatus) | **PATCH** /partner-requests/{id}/status | [Super Admin] Update partner registration request status (CONTACTED / APPROVED / REJECTED)


# **partnerRequestsControllerCreate**
> PartnerRequestsControllerCreate200Response partnerRequestsControllerCreate(createPartnerRequestDto)

Submit a Register as a Partner request (auto-notifies all Super Admins)

### Example
```dart
import 'package:api/api.dart';

final api = Api().getPartnerRequestsApi();
final CreatePartnerRequestDto createPartnerRequestDto = ; // CreatePartnerRequestDto | 

try {
    final response = api.partnerRequestsControllerCreate(createPartnerRequestDto);
    print(response);
} on DioException catch (e) {
    print('Exception when calling PartnerRequestsApi->partnerRequestsControllerCreate: $e\n');
}
```

### Parameters

Name | Type | Description  | Notes
------------- | ------------- | ------------- | -------------
 **createPartnerRequestDto** | [**CreatePartnerRequestDto**](CreatePartnerRequestDto.md)|  | 

### Return type

[**PartnerRequestsControllerCreate200Response**](PartnerRequestsControllerCreate200Response.md)

### Authorization

[bearer](../README.md#bearer)

### HTTP request headers

 - **Content-Type**: application/json
 - **Accept**: application/json

[[Back to top]](#) [[Back to API list]](../README.md#documentation-for-api-endpoints) [[Back to Model list]](../README.md#documentation-for-models) [[Back to README]](../README.md)

# **partnerRequestsControllerFindAll**
> PartnerRequestsControllerFindAll200Response partnerRequestsControllerFindAll(status, page, limit)

[Super Admin] List all partner registration requests

### Example
```dart
import 'package:api/api.dart';

final api = Api().getPartnerRequestsApi();
final PartnerRequestStatus status = ; // PartnerRequestStatus | 
final num page = 1; // num | 
final num limit = 20; // num | 

try {
    final response = api.partnerRequestsControllerFindAll(status, page, limit);
    print(response);
} on DioException catch (e) {
    print('Exception when calling PartnerRequestsApi->partnerRequestsControllerFindAll: $e\n');
}
```

### Parameters

Name | Type | Description  | Notes
------------- | ------------- | ------------- | -------------
 **status** | [**PartnerRequestStatus**](.md)|  | [optional] 
 **page** | **num**|  | [optional] [default to 1]
 **limit** | **num**|  | [optional] [default to 20]

### Return type

[**PartnerRequestsControllerFindAll200Response**](PartnerRequestsControllerFindAll200Response.md)

### Authorization

[bearer](../README.md#bearer)

### HTTP request headers

 - **Content-Type**: Not defined
 - **Accept**: application/json

[[Back to top]](#) [[Back to API list]](../README.md#documentation-for-api-endpoints) [[Back to Model list]](../README.md#documentation-for-models) [[Back to README]](../README.md)

# **partnerRequestsControllerFindOne**
> PartnerRequestsControllerCreate200Response partnerRequestsControllerFindOne(id)

[Super Admin] Get details of a partner registration request

### Example
```dart
import 'package:api/api.dart';

final api = Api().getPartnerRequestsApi();
final String id = id_example; // String | 

try {
    final response = api.partnerRequestsControllerFindOne(id);
    print(response);
} on DioException catch (e) {
    print('Exception when calling PartnerRequestsApi->partnerRequestsControllerFindOne: $e\n');
}
```

### Parameters

Name | Type | Description  | Notes
------------- | ------------- | ------------- | -------------
 **id** | **String**|  | 

### Return type

[**PartnerRequestsControllerCreate200Response**](PartnerRequestsControllerCreate200Response.md)

### Authorization

[bearer](../README.md#bearer)

### HTTP request headers

 - **Content-Type**: Not defined
 - **Accept**: application/json

[[Back to top]](#) [[Back to API list]](../README.md#documentation-for-api-endpoints) [[Back to Model list]](../README.md#documentation-for-models) [[Back to README]](../README.md)

# **partnerRequestsControllerListMine**
> PartnerRequestsControllerListMine200Response partnerRequestsControllerListMine()

List my submitted partner registration requests

### Example
```dart
import 'package:api/api.dart';

final api = Api().getPartnerRequestsApi();

try {
    final response = api.partnerRequestsControllerListMine();
    print(response);
} on DioException catch (e) {
    print('Exception when calling PartnerRequestsApi->partnerRequestsControllerListMine: $e\n');
}
```

### Parameters
This endpoint does not need any parameter.

### Return type

[**PartnerRequestsControllerListMine200Response**](PartnerRequestsControllerListMine200Response.md)

### Authorization

[bearer](../README.md#bearer)

### HTTP request headers

 - **Content-Type**: Not defined
 - **Accept**: application/json

[[Back to top]](#) [[Back to API list]](../README.md#documentation-for-api-endpoints) [[Back to Model list]](../README.md#documentation-for-models) [[Back to README]](../README.md)

# **partnerRequestsControllerUpdateStatus**
> PartnerRequestsControllerCreate200Response partnerRequestsControllerUpdateStatus(id, updatePartnerRequestStatusDto)

[Super Admin] Update partner registration request status (CONTACTED / APPROVED / REJECTED)

### Example
```dart
import 'package:api/api.dart';

final api = Api().getPartnerRequestsApi();
final String id = id_example; // String | 
final UpdatePartnerRequestStatusDto updatePartnerRequestStatusDto = ; // UpdatePartnerRequestStatusDto | 

try {
    final response = api.partnerRequestsControllerUpdateStatus(id, updatePartnerRequestStatusDto);
    print(response);
} on DioException catch (e) {
    print('Exception when calling PartnerRequestsApi->partnerRequestsControllerUpdateStatus: $e\n');
}
```

### Parameters

Name | Type | Description  | Notes
------------- | ------------- | ------------- | -------------
 **id** | **String**|  | 
 **updatePartnerRequestStatusDto** | [**UpdatePartnerRequestStatusDto**](UpdatePartnerRequestStatusDto.md)|  | 

### Return type

[**PartnerRequestsControllerCreate200Response**](PartnerRequestsControllerCreate200Response.md)

### Authorization

[bearer](../README.md#bearer)

### HTTP request headers

 - **Content-Type**: application/json
 - **Accept**: application/json

[[Back to top]](#) [[Back to API list]](../README.md#documentation-for-api-endpoints) [[Back to Model list]](../README.md#documentation-for-models) [[Back to README]](../README.md)

