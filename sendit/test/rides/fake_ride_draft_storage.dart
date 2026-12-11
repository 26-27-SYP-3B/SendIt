import 'package:sendit/rides/models/ride.dart';
import 'package:sendit/rides/services/ride_draft_storage.dart';

class MemoryRideDraftStorage implements RideDraftStorage {
  Ride? draft;
  bool failLoad = false;
  bool failSave = false;
  bool failClear = false;
  int saves = 0;

  @override
  Future<Ride?> load() async {
    if (failLoad) throw StateError('Read failed');
    return draft;
  }

  @override
  Future<void> save(Ride value) async {
    if (failSave) throw StateError('Write failed');
    saves++;
    draft = value;
  }

  @override
  Future<void> clear() async {
    if (failClear) throw StateError('Delete failed');
    draft = null;
  }
}
