import 'package:flutter/material.dart';
import '../models/place.dart';

class ExploreTabWidget extends StatelessWidget {
  final bool hasRoute;
  final bool isRouteTooLong; // Tham số mới
  final List<Place> pois;
  final bool isLoading;
  final VoidCallback onFindPois;
  final VoidCallback onFindNearbyPois;
  final ValueChanged<Place> onPoiSelected;

  const ExploreTabWidget({
    super.key,
    required this.hasRoute,
    required this.isRouteTooLong, // Thêm vào constructor
    required this.pois,
    required this.isLoading,
    required this.onFindPois,
    required this.onFindNearbyPois,
    required this.onPoiSelected,
  });

  IconData _getIconForPlace(Place place) {
    final name = place.name.toLowerCase();
    final amenity = place.amenity.toLowerCase();

    if (name.contains('trường') || amenity.contains('education')) {
      return Icons.school_outlined;
    }
    if (name.contains('chùa') || name.contains('đền') || name.contains('nhà thờ') || name.contains('masjid') || amenity.contains('worship')) {
      return Icons.account_balance_outlined;
    }
    if (name.contains('bảo tàng') || amenity.contains('museum')) {
      return Icons.museum_outlined;
    }
    if (name.contains('di tích') || name.contains('exhibition') || amenity.contains('tourism')) {
      return Icons.attractions_outlined;
    }
    if (name.contains('nhà hàng') || amenity.contains('catering') || amenity.contains('restaurant')) {
      return Icons.restaurant_outlined;
    }
    return Icons.location_on_outlined;
  }

  @override
  Widget build(BuildContext context) {
    // Logic cho nút "Dọc tuyến đường"
    final findAlongRouteButton = ElevatedButton.icon(
      onPressed: hasRoute && !isRouteTooLong ? onFindPois : null, // Vô hiệu hóa khi không có đường hoặc đường quá dài
      icon: const Icon(Icons.linear_scale),
      label: const Text('Dọc tuyến đường'),
      style: ElevatedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 14),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      ),
    );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0),
        child: Column(
          children: [
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: onFindNearbyPois,
                    icon: const Icon(Icons.near_me_outlined),
                    label: const Text('Tìm lân cận'),
                     style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  // Nếu tuyến đường quá dài, bọc nút trong Tooltip để giải thích
                  child: isRouteTooLong 
                    ? Tooltip(
                        message: 'Tuyến đường quá dài để tìm kiếm dọc theo.',
                        child: findAlongRouteButton,
                      )
                    : findAlongRouteButton,
                ),
              ],
            ),
            const SizedBox(height: 24),
            if (isLoading)
              const Expanded(
                child: Center(child: CircularProgressIndicator()),
              )
            else if (pois.isEmpty)
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.search_off, size: 64, color: Colors.grey.shade400),
                      const SizedBox(height: 16),
                      const Text(
                        'Không có địa điểm nào được tìm thấy.',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Hãy thử tạo tuyến đường hoặc tìm lân cận.', 
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              )
            else
              Expanded(
                child: ListView.builder(
                  itemCount: pois.length,
                  itemBuilder: (context, index) {
                    final place = pois[index];
                    return Card(
                      margin: const EdgeInsets.symmetric(vertical: 6.0),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
                          child: Icon(
                            _getIconForPlace(place),
                            color: Theme.of(context).colorScheme.onSecondaryContainer,
                          ),
                        ),
                        title: Text(place.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: place.amenity.isNotEmpty ? Text(place.amenity) : null,
                        onTap: () => onPoiSelected(place),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

