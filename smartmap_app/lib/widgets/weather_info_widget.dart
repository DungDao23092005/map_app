import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/weather.dart';

class WeatherInfoWidget extends StatelessWidget {
  final List<Forecast> routeForecasts;
  final bool isLoading;

  const WeatherInfoWidget({
    super.key,
    required this.routeForecasts,
    required this.isLoading,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 16),
            Text(
              'Dự báo thời tiết',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'Xem dự báo cho các địa điểm chính trên tuyến đường của bạn.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey.shade600),
            ),
            const SizedBox(height: 24),
            if (isLoading)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else if (routeForecasts.isEmpty)
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.route_outlined, size: 64, color: Colors.grey.shade400),
                      const SizedBox(height: 16),
                      const Text(
                        'Chưa có tuyến đường',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Hãy tạo một tuyến đường trên bản đồ để xem dự báo thời tiết.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              )
            else
              Expanded(
                child: ListView.separated(
                  itemCount: routeForecasts.length,
                  separatorBuilder: (context, index) => const SizedBox(height: 24),
                  itemBuilder: (context, index) {
                    final forecast = routeForecasts[index];
                    return _buildForecastCard(context, forecast);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildForecastCard(BuildContext context, Forecast forecast) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          forecast.locationName,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 140,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: forecast.hourlyForecast.length,
            separatorBuilder: (context, index) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final weather = forecast.hourlyForecast[index];
              final isFirst = index == 0;
              return _buildHourlyForecastItem(context, weather, isFirst);
            },
          ),
        )
      ],
    );
  }

  Widget _buildHourlyForecastItem(BuildContext context, Weather weather, bool isFirst) {
    return Card(
      color: isFirst ? Theme.of(context).primaryColor : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            Text(
              isFirst ? 'Hiện tại' : DateFormat('HH:mm').format(weather.time),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isFirst ? Colors.white : Colors.black87,
              ),
            ),
            Image.network(
              weather.iconUrl,
              width: 50,
              height: 50,
              errorBuilder: (context, error, stackTrace) => Icon(
                Icons.cloud_off, 
                color: isFirst ? Colors.white70 : Colors.grey,
              ),
            ),
            Text(
              '${weather.temperature.round()}°C',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isFirst ? Colors.white : Colors.black,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

