class Weather {
  final String description;
  final String iconCode;
  final double temperature;
  final DateTime time;

  Weather({
    required this.description,
    required this.iconCode,
    required this.temperature,
    required this.time,
  });

  String get iconUrl => 'https://openweathermap.org/img/wn/$iconCode@2x.png';

  factory Weather.fromForecastJson(Map<String, dynamic> json) {
    return Weather(
      description: json['weather'][0]['description'] ?? 'Không rõ',
      iconCode: json['weather'][0]['icon'] ?? '01d',
      temperature: (json['main']['temp'] as num).toDouble(),
      time: DateTime.fromMillisecondsSinceEpoch((json['dt'] as int) * 1000),
    );
  }
}

class Forecast {
  final String locationName;
  final List<Weather> hourlyForecast;

  Forecast({required this.locationName, required this.hourlyForecast});
}

