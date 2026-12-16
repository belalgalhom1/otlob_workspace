// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'split_order_summary_dto.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$SplitOrderSummaryDto extends SplitOrderSummaryDto {
  @override
  final String id;
  @override
  final String orderNumber;
  @override
  final JsonObject? vendorId;
  @override
  final JsonObject? vendorName;
  @override
  final JsonObject? vendorNameAr;
  @override
  final num subtotal;
  @override
  final num deliveryFee;
  @override
  final num grandTotal;
  @override
  final JsonObject? distanceKm;
  @override
  final String status;

  factory _$SplitOrderSummaryDto([
    void Function(SplitOrderSummaryDtoBuilder)? updates,
  ]) => (SplitOrderSummaryDtoBuilder()..update(updates))._build();

  _$SplitOrderSummaryDto._({
    required this.id,
    required this.orderNumber,
    this.vendorId,
    this.vendorName,
    this.vendorNameAr,
    required this.subtotal,
    required this.deliveryFee,
    required this.grandTotal,
    this.distanceKm,
    required this.status,
  }) : super._();
  @override
  SplitOrderSummaryDto rebuild(
    void Function(SplitOrderSummaryDtoBuilder) updates,
  ) => (toBuilder()..update(updates)).build();

  @override
  SplitOrderSummaryDtoBuilder toBuilder() =>
      SplitOrderSummaryDtoBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is SplitOrderSummaryDto &&
        id == other.id &&
        orderNumber == other.orderNumber &&
        vendorId == other.vendorId &&
        vendorName == other.vendorName &&
        vendorNameAr == other.vendorNameAr &&
        subtotal == other.subtotal &&
        deliveryFee == other.deliveryFee &&
        grandTotal == other.grandTotal &&
        distanceKm == other.distanceKm &&
        status == other.status;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, id.hashCode);
    _$hash = $jc(_$hash, orderNumber.hashCode);
    _$hash = $jc(_$hash, vendorId.hashCode);
    _$hash = $jc(_$hash, vendorName.hashCode);
    _$hash = $jc(_$hash, vendorNameAr.hashCode);
    _$hash = $jc(_$hash, subtotal.hashCode);
    _$hash = $jc(_$hash, deliveryFee.hashCode);
    _$hash = $jc(_$hash, grandTotal.hashCode);
    _$hash = $jc(_$hash, distanceKm.hashCode);
    _$hash = $jc(_$hash, status.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'SplitOrderSummaryDto')
          ..add('id', id)
          ..add('orderNumber', orderNumber)
          ..add('vendorId', vendorId)
          ..add('vendorName', vendorName)
          ..add('vendorNameAr', vendorNameAr)
          ..add('subtotal', subtotal)
          ..add('deliveryFee', deliveryFee)
          ..add('grandTotal', grandTotal)
          ..add('distanceKm', distanceKm)
          ..add('status', status))
        .toString();
  }
}

class SplitOrderSummaryDtoBuilder
    implements Builder<SplitOrderSummaryDto, SplitOrderSummaryDtoBuilder> {
  _$SplitOrderSummaryDto? _$v;

  String? _id;
  String? get id => _$this._id;
  set id(String? id) => _$this._id = id;

  String? _orderNumber;
  String? get orderNumber => _$this._orderNumber;
  set orderNumber(String? orderNumber) => _$this._orderNumber = orderNumber;

  JsonObject? _vendorId;
  JsonObject? get vendorId => _$this._vendorId;
  set vendorId(JsonObject? vendorId) => _$this._vendorId = vendorId;

  JsonObject? _vendorName;
  JsonObject? get vendorName => _$this._vendorName;
  set vendorName(JsonObject? vendorName) => _$this._vendorName = vendorName;

  JsonObject? _vendorNameAr;
  JsonObject? get vendorNameAr => _$this._vendorNameAr;
  set vendorNameAr(JsonObject? vendorNameAr) =>
      _$this._vendorNameAr = vendorNameAr;

  num? _subtotal;
  num? get subtotal => _$this._subtotal;
  set subtotal(num? subtotal) => _$this._subtotal = subtotal;

  num? _deliveryFee;
  num? get deliveryFee => _$this._deliveryFee;
  set deliveryFee(num? deliveryFee) => _$this._deliveryFee = deliveryFee;

  num? _grandTotal;
  num? get grandTotal => _$this._grandTotal;
  set grandTotal(num? grandTotal) => _$this._grandTotal = grandTotal;

  JsonObject? _distanceKm;
  JsonObject? get distanceKm => _$this._distanceKm;
  set distanceKm(JsonObject? distanceKm) => _$this._distanceKm = distanceKm;

  String? _status;
  String? get status => _$this._status;
  set status(String? status) => _$this._status = status;

  SplitOrderSummaryDtoBuilder() {
    SplitOrderSummaryDto._defaults(this);
  }

  SplitOrderSummaryDtoBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _id = $v.id;
      _orderNumber = $v.orderNumber;
      _vendorId = $v.vendorId;
      _vendorName = $v.vendorName;
      _vendorNameAr = $v.vendorNameAr;
      _subtotal = $v.subtotal;
      _deliveryFee = $v.deliveryFee;
      _grandTotal = $v.grandTotal;
      _distanceKm = $v.distanceKm;
      _status = $v.status;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(SplitOrderSummaryDto other) {
    _$v = other as _$SplitOrderSummaryDto;
  }

  @override
  void update(void Function(SplitOrderSummaryDtoBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  SplitOrderSummaryDto build() => _build();

  _$SplitOrderSummaryDto _build() {
    final _$result =
        _$v ??
        _$SplitOrderSummaryDto._(
          id: BuiltValueNullFieldError.checkNotNull(
            id,
            r'SplitOrderSummaryDto',
            'id',
          ),
          orderNumber: BuiltValueNullFieldError.checkNotNull(
            orderNumber,
            r'SplitOrderSummaryDto',
            'orderNumber',
          ),
          vendorId: vendorId,
          vendorName: vendorName,
          vendorNameAr: vendorNameAr,
          subtotal: BuiltValueNullFieldError.checkNotNull(
            subtotal,
            r'SplitOrderSummaryDto',
            'subtotal',
          ),
          deliveryFee: BuiltValueNullFieldError.checkNotNull(
            deliveryFee,
            r'SplitOrderSummaryDto',
            'deliveryFee',
          ),
          grandTotal: BuiltValueNullFieldError.checkNotNull(
            grandTotal,
            r'SplitOrderSummaryDto',
            'grandTotal',
          ),
          distanceKm: distanceKm,
          status: BuiltValueNullFieldError.checkNotNull(
            status,
            r'SplitOrderSummaryDto',
            'status',
          ),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
