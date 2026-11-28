import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'diary_entry.dart';

class DiaryPage extends StatefulWidget {
  const DiaryPage({super.key});

  @override
  State<DiaryPage> createState() => _DiaryPageState();
}

class _DiaryPageState extends State<DiaryPage> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _captionController = TextEditingController();

  String? _photoPath;
  Position? _position;
  bool _isLoading = false;
  List<DiaryEntry> _entries = [];

  @override
  void initState() {
    super.initState();
    // Load saved entries when the app starts
    _loadEntries();
  }

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  // ---------- Helpers ----------

  void _showMessage(String text, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), action: action),
    );
  }

  // Format: 2026-11-24 14:30:15
  String _formatTime(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)} '
        '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }

  // Format: 43.2389° N, 76.8897° E
  String _formatCoords(double lat, double lng) {
    final latText = '${lat.abs().toStringAsFixed(4)}° ${lat >= 0 ? 'N' : 'S'}';
    final lngText = '${lng.abs().toStringAsFixed(4)}° ${lng >= 0 ? 'E' : 'W'}';
    return '$latText, $lngText';
  }

  // ---------- Storage (SharedPreferences + JSON) ----------

  Future<void> _loadEntries() async {
    final prefs = await SharedPreferences.getInstance();
    final String? data = prefs.getString('diary_entries');
    if (data == null) return;

    // 1. JSON string -> List
    final List<dynamic> list = jsonDecode(data);

    // 2. List -> DiaryEntry objects
    setState(() {
      _entries = list.map((e) => DiaryEntry.fromJson(e)).toList();
    });
  }

  Future<void> _saveEntries() async {
    final prefs = await SharedPreferences.getInstance();
    // DiaryEntry objects -> JSON string
    final String data = jsonEncode(_entries.map((e) => e.toJson()).toList());
    await prefs.setString('diary_entries', data);
  }

  // ---------- Camera & Gallery ----------

  Future<void> _pickImage(ImageSource source) async {
    try {
      // 1. Open camera or gallery (with compression)
      final XFile? photo = await _picker.pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 1080,
      );

      // 2. User pressed Cancel
      if (photo == null) {
        if (!mounted) return;
        _showMessage('No photo selected');
        return;
      }

      // 3. Copy photo to the permanent app folder
      final dir = await getApplicationDocumentsDirectory();
      final fileName = 'photo_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final File saved = await File(photo.path).copy('${dir.path}/$fileName');

      setState(() {
        _photoPath = saved.path;
      });

      // 4. Get GPS automatically after taking a photo
      if (source == ImageSource.camera) {
        await _getLocation();
      }
    } catch (e) {
      // Camera / gallery access denied or other error
      if (!mounted) return;
      _showMessage(
        'Cannot open ${source == ImageSource.camera ? 'camera' : 'gallery'}. '
        'Check permissions.',
        action: SnackBarAction(label: 'Settings', onPressed: openAppSettings),
      );
    }
  }

  // ---------- GPS ----------

  Future<void> _getLocation() async {
    setState(() {
      _isLoading = true;
    });

    try {
      // 1. Check GPS enabled
      final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _showGpsDialog();
        return;
      }

      // 2. Check permission, request if denied
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      // 3. User denied permission
      if (permission == LocationPermission.denied) {
        if (!mounted) return;
        _showMessage('Location permission denied');
        return;
      }

      // 4. Permission denied forever -> open app settings
      if (permission == LocationPermission.deniedForever) {
        _showSettingsDialog();
        return;
      }

      // 5. Get current position
      final Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      setState(() {
        _position = position;
      });
    } catch (e) {
      if (!mounted) return;
      _showMessage('Could not get location: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // Ask user to turn on GPS
  void _showGpsDialog() {
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('GPS is off'),
        content: const Text('Please turn on location services to tag your photo.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              Geolocator.openLocationSettings();
            },
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
  }

  // Permission permanently denied
  void _showSettingsDialog() {
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Permission needed'),
        content: const Text(
          'Location permission is permanently denied. '
          'Please allow it in the app settings.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              openAppSettings();
            },
            child: const Text('App Settings'),
          ),
        ],
      ),
    );
  }

  // ---------- Diary ----------

  Future<void> _saveEntry() async {
    // 1. Photo is required
    if (_photoPath == null) {
      _showMessage('Please take or pick a photo first');
      return;
    }

    // 2. GPS is required
    if (_position == null) {
      _showMessage('No GPS yet. Please press "Fetch Current GPS Location"');
      return;
    }

    // 3. Create new entry
    final entry = DiaryEntry(
      photoPath: _photoPath!,
      timestamp: DateTime.now(),
      latitude: _position!.latitude,
      longitude: _position!.longitude,
      caption: _captionController.text.trim(),
    );

    // 4. Add to list and clear the form
    setState(() {
      _entries.insert(0, entry);
      _photoPath = null;
      _position = null;
      _captionController.clear();
    });

    // 5. Save offline
    await _saveEntries();
    if (!mounted) return;
    _showMessage('Entry saved to diary');
  }

  // ---------- UI ----------

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 100,
            child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Narxoz Photo Journal'),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Photo preview
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Container(
                height: 250,
                color: Colors.grey.shade200,
                child: _photoPath != null
                    ? Image.file(File(_photoPath!), fit: BoxFit.cover)
                    : const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.camera_alt, size: 64, color: Colors.grey),
                          SizedBox(height: 8),
                          Text('No photo yet', style: TextStyle(color: Colors.grey)),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 16),

            // GPS info
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: _isLoading
                    ? const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    : Column(
                        children: [
                          _infoRow('Latitude',
                              _position?.latitude.toStringAsFixed(6) ?? '-'),
                          _infoRow('Longitude',
                              _position?.longitude.toStringAsFixed(6) ?? '-'),
                          _infoRow(
                              'Accuracy',
                              _position != null
                                  ? '± ${_position!.accuracy.toStringAsFixed(1)} m'
                                  : '-'),
                          _infoRow(
                              'Timestamp',
                              _position != null
                                  ? _formatTime(_position!.timestamp.toLocal())
                                  : '-'),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 16),

            // Camera & Gallery buttons
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _pickImage(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt),
                    label: const Text('Take Photo'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickImage(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library),
                    label: const Text('Pick Gallery'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // GPS button
            ElevatedButton.icon(
              onPressed: _isLoading ? null : _getLocation,
              icon: const Icon(Icons.my_location),
              label: const Text('Fetch Current GPS Location'),
            ),
            const SizedBox(height: 16),

            // Caption
            TextField(
              controller: _captionController,
              decoration: const InputDecoration(
                labelText: 'Caption',
                hintText: 'What is happening here?',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),

            // Save button
            FilledButton(
              onPressed: _saveEntry,
              child: const Text('SAVE ENTRY TO DIARY'),
            ),
            const SizedBox(height: 24),

            // Diary list
            Text('Diary Entries', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            if (_entries.isEmpty)
              const Text('No entries yet', style: TextStyle(color: Colors.grey))
            else
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _entries.length,
                itemBuilder: (context, index) {
                  final entry = _entries[index];
                  return Card(
                    child: ListTile(
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.file(
                          File(entry.photoPath),
                          width: 56,
                          height: 56,
                          fit: BoxFit.cover,
                          // Photo file was deleted
                          errorBuilder: (context, error, stack) =>
                              const Icon(Icons.broken_image, size: 56),
                        ),
                      ),
                      title: Text(
                          entry.caption.isEmpty ? '(no caption)' : entry.caption),
                      subtitle: Text(
                        '${_formatCoords(entry.latitude, entry.longitude)}\n'
                        '${_formatTime(entry.timestamp)}',
                      ),
                      isThreeLine: true,
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
