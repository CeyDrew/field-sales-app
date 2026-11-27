import 'package:latlong2/latlong.dart';

typedef Stop = ({int id, LatLng? position});

/// Nearest-neighbour ordering from [start], improved with 2-opt.
///
/// Good enough for one driver's 8–30 stops and runs on the device offline;
/// no routing service or API key needed. Distances are straight-line, so it
/// orders stops, it does not plan streets. Stops without coordinates keep
/// their relative order at the end.
List<int> planRoute(LatLng start, List<Stop> stops) {
  const distance = Distance();
  final located = stops.where((s) => s.position != null).toList();
  final unlocated = stops.where((s) => s.position == null).map((s) => s.id);

  final route = <Stop>[];
  var current = start;
  final remaining = [...located];
  while (remaining.isNotEmpty) {
    remaining.sort(
      (a, b) => distance(
        current,
        a.position!,
      ).compareTo(distance(current, b.position!)),
    );
    final next = remaining.removeAt(0);
    route.add(next);
    current = next.position!;
  }

  _twoOpt(start, route, distance);
  return [...route.map((s) => s.id), ...unlocated];
}

double routeLength(LatLng start, List<LatLng> points) {
  const distance = Distance();
  var total = 0.0;
  var current = start;
  for (final p in points) {
    total += distance(current, p);
    current = p;
  }
  return total;
}

/// Reverses segments while that shortens the open path start → stops.
void _twoOpt(LatLng start, List<Stop> route, Distance distance) {
  LatLng at(int i) => i < 0 ? start : route[i].position!;
  var improved = true;
  while (improved) {
    improved = false;
    for (var i = 0; i < route.length - 1; i++) {
      for (var k = i + 1; k < route.length; k++) {
        final before =
            distance(at(i - 1), at(i)) +
            (k + 1 < route.length ? distance(at(k), at(k + 1)) : 0);
        final after =
            distance(at(i - 1), at(k)) +
            (k + 1 < route.length ? distance(at(i), at(k + 1)) : 0);
        if (after + 1e-6 < before) {
          final reversed = route.sublist(i, k + 1).reversed.toList();
          route.replaceRange(i, k + 1, reversed);
          improved = true;
        }
      }
    }
  }
}
