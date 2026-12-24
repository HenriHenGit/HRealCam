import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

class LocationResult {
  /// Line 2: street address, e.g. "1078 Đường Lê Văn Lương"
  final String streetAddress;

  /// Line 3: area / full city name, e.g. "Thành phố Hồ Chí Minh"
  final String area;

  /// Line 4: short city / province name, e.g. "Hồ Chí Minh"
  final String shortCity;

  final String? error;

  const LocationResult({
    this.streetAddress = '',
    this.area = '',
    this.shortCity = '',
    this.error,
  });

  static const Set<String> _municipalityNames = {
    'hồ chí minh',
    'hà nội',
    'đà nẵng',
    'hải phòng',
    'cần thơ',
    'huế',
  };

  static String deriveShortCity(String rawArea) {
    final trimmed = rawArea.trim();
    if (trimmed.isEmpty) return '';
    return trimmed
        .replaceFirst(
          RegExp(r'^(Thành phố|TP\.?|Tỉnh)\s+', caseSensitive: false),
          '',
        )
        .trim();
  }

  static String deriveFullArea(String rawArea) {
    final trimmed = rawArea.trim();
    if (trimmed.isEmpty) return '';
    if (RegExp(r'^(Thành phố|TP\.?|Tỉnh)\s+', caseSensitive: false)
        .hasMatch(trimmed)) {
      return trimmed.replaceFirst(
        RegExp(r'^TP\.?\s+', caseSensitive: false),
        'Thành phố ',
      );
    }
    if (_municipalityNames.contains(trimmed.toLowerCase())) {
      return 'Thành phố $trimmed';
    }
    return trimmed;
  }

  static String normalizeStreet(String rawStreet) {
    final firstPart = rawStreet.split(',').first.trim();
    if (firstPart.isEmpty) return '';
    return firstPart.replaceAllMapped(
      RegExp(r'(^|\s)Đ\.\s*'),
      (m) => '${m.group(1)}Đường ',
    );
  }
}

class LocationService {
  static Future<LocationResult> getCurrentLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return const LocationResult(
          error: 'Dịch vụ vị trí (GPS) đang tắt',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          return const LocationResult(
            error: 'Chưa cấp quyền truy cập vị trí',
          );
        }
      }

      if (permission == LocationPermission.deniedForever) {
        return const LocationResult(
          error: 'Quyền vị trí bị từ chối vĩnh viễn',
        );
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );

      String streetAddress = '';
      String area = '';
      String shortCity = '';

      try {
        final placemarks = await Geocoding().placemarkFromCoordinates(
          position.latitude,
          position.longitude,
        );
        if (placemarks.isNotEmpty) {
          final p = placemarks.first;

          final subThoroughfare = p.subThoroughfare?.trim() ?? '';
          final thoroughfare = p.thoroughfare?.trim() ?? '';
          final street = p.street?.trim() ?? '';

          if (thoroughfare.isNotEmpty) {
            final combined = [subThoroughfare, thoroughfare]
                .where((s) => s.isNotEmpty)
                .join(' ');
            streetAddress = LocationResult.normalizeStreet(combined);
          } else if (street.isNotEmpty) {
            streetAddress = LocationResult.normalizeStreet(street);
          }

          final adminArea = p.administrativeArea?.trim() ?? '';
          final locality = p.locality?.trim() ?? '';
          final subAdmin = p.subAdministrativeArea?.trim() ?? '';

          final rawArea = adminArea.isNotEmpty
              ? adminArea
              : (locality.isNotEmpty ? locality : subAdmin);

          area = LocationResult.deriveFullArea(rawArea);
          shortCity = LocationResult.deriveShortCity(rawArea);
        }
      } catch (_) {
        // Reverse geocoding may fail offline
      }

      return LocationResult(
        streetAddress: streetAddress,
        area: area,
        shortCity: shortCity,
      );
    } catch (e) {
      return LocationResult(error: 'Không thể lấy vị trí: $e');
    }
  }
}
