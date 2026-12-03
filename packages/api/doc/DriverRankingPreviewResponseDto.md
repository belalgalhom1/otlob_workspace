# api.model.DriverRankingPreviewResponseDto

## Load the model package
```dart
import 'package:api/api.dart';
```

## Properties
Name | Type | Description | Notes
------------ | ------------- | ------------- | -------------
**week** | [**RankingWeekWindowDto**](RankingWeekWindowDto.md) |  | 
**goldThreshold** | **num** |  | 
**silverThreshold** | **num** |  | 
**shiftGraceMinutes** | **num** |  | 
**alreadyExecuted** | **bool** |  | 
**totalDrivers** | **num** |  | 
**promotedCount** | **num** |  | 
**demotedCount** | **num** |  | 
**unchangedCount** | **num** |  | 
**inactiveCount** | **num** |  | 
**drivers** | [**BuiltList&lt;DriverRankingPreviewItemDto&gt;**](DriverRankingPreviewItemDto.md) |  | 
**meta** | [**DriverRankingPaginationMetaDto**](DriverRankingPaginationMetaDto.md) |  | 

[[Back to Model list]](../README.md#documentation-for-models) [[Back to API list]](../README.md#documentation-for-api-endpoints) [[Back to README]](../README.md)


