import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import '../models/weather.dart';

class WeatherApiService {
  final String apiKey;
  static const String _baseUrl = 'https://api.openweathermap.org/data/2.5';

  WeatherApiService({required this.apiKey});

  Future<Forecast> fetchForecast(LatLng location) async {
    if (apiKey.isEmpty) {
      throw Exception('OpenWeatherMap API key is missing.');
    }
    final url = '$_baseUrl/forecast?lat=${location.latitude}&lon=${location.longitude}&appid=$apiKey&units=metric&lang=vi';
    final response = await http.get(Uri.parse(url));

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      final List<Weather> hourly = (data['list'] as List)
          .map((item) => Weather.fromForecastJson(item))
          .toList();
      
      // Lấy 8 điểm dữ liệu đầu tiên (tương đương 24 giờ)
      final eightPointsForecast = hourly.take(8).toList();

      return Forecast(
        locationName: data['city']['name'] ?? 'Vị trí không xác định',
        hourlyForecast: eightPointsForecast,
      );
    } else {
      throw Exception('Failed to load weather forecast. Status code: ${response.statusCode}');
    }
  }
}

