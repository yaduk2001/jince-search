import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

class ImageCapturePage extends StatefulWidget {
  const ImageCapturePage({super.key});

  @override
  State<ImageCapturePage> createState() => _ImageCapturePageState();
}

class _ImageCapturePageState extends State<ImageCapturePage> {
  final ImagePicker _picker = ImagePicker();
  final textRecognizer = TextRecognizer();
  String recognizedText = '';

  Future<void> _processImage(ImageSource source) async {
    try {
      final XFile? image = await _picker.pickImage(source: source);
      if (image == null) return;

      final inputImage = InputImage.fromFilePath(image.path);
      final recognizedText = await textRecognizer.processImage(inputImage);
      
      print('Debug - Raw OCR text: ${recognizedText.text}');
      
      setState(() {
        this.recognizedText = recognizedText.text;
      });
      
      // Search for medicine information
      if (recognizedText.text.isNotEmpty) {
        await _searchMedicineInfo(recognizedText.text);
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    }
  }

  Future<void> _searchMedicineInfo(String query) async {
    try {
      // Clean and sanitize the query
      String searchQuery = query
          .split('\n')[0]
          .split(' ')
          .take(3)
          .join(' ')
          .replaceAll(RegExp(r'[^\w\s]'), '')
          .trim();
      
      if (searchQuery.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No valid text found to search'),
            duration: Duration(seconds: 3),
          ),
        );
        return;
      }

      final response = await http.get(
        Uri.parse('https://api.fda.gov/drug/label.json?search=openfda.brand_name:"${Uri.encodeComponent(searchQuery)}"&limit=1'),
        headers: {
          'Accept': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['results'] != null && data['results'].isNotEmpty) {
          final medicineData = data['results'][0];
          _showResultDialog({
            'name': searchQuery,
            'description': _getFirstItem(medicineData['description']),
            'usage': _getFirstItem(medicineData['indications_and_usage']),
            'sideEffects': _getFirstItem(medicineData['adverse_reactions']),
            'warnings': _getFirstItem(medicineData['warnings']),
          });
        } else {
          return _tryGeneralSearch(searchQuery);
        }
      } else if (response.statusCode == 404 || response.statusCode == 400) {
        return _tryGeneralSearch(searchQuery);
      } else {
        throw Exception('Failed to load search results (Status: ${response.statusCode})');
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Search error: ${e.toString()}'),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  // Helper method to safely get the first item from a list
  String _getFirstItem(dynamic list) {
    if (list == null) return 'N/A';
    if (list is List && list.isNotEmpty) return list[0].toString();
    return 'N/A';
  }

  Future<void> _tryGeneralSearch(String query) async {
    try {
      final response = await http.get(
        Uri.parse('https://api.fda.gov/drug/label.json?search=openfda.generic_name:"${Uri.encodeComponent(query)}" OR openfda.substance_name:"${Uri.encodeComponent(query)}"&limit=1'),
        headers: {
          'Accept': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['results'] != null && data['results'].isNotEmpty) {
          final medicineData = data['results'][0];
          _showResultDialog({
            'name': query,
            'description': _getFirstItem(medicineData['description']),
            'usage': _getFirstItem(medicineData['indications_and_usage']),
            'sideEffects': _getFirstItem(medicineData['adverse_reactions']),
            'warnings': _getFirstItem(medicineData['warnings']),
          });
        } else {
          return _tryFinalSearch(query);
        }
      } else {
        return _tryFinalSearch(query);
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Search error: ${e.toString()}'),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  Future<void> _tryFinalSearch(String query) async {
    try {
      final response = await http.get(
        Uri.parse('https://api.fda.gov/drug/label.json?search=${Uri.encodeComponent(query)}&limit=1'),
        headers: {
          'Accept': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['results'] != null && data['results'].isNotEmpty) {
          final medicineData = data['results'][0];
          _showResultDialog({
            'name': query,
            'description': _getFirstItem(medicineData['description']),
            'usage': _getFirstItem(medicineData['indications_and_usage']),
            'sideEffects': _getFirstItem(medicineData['adverse_reactions']),
            'warnings': _getFirstItem(medicineData['warnings']),
          });
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('No medicine information found'),
              duration: Duration(seconds: 3),
            ),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to find medicine information'),
            duration: Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Search error: ${e.toString()}'),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  void _showResultDialog(Map<String, dynamic> data) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Container(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Medicine: ${data['name']}',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 20),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildInfoSection('Description', data['description']),
                        _buildInfoSection('Usage', data['usage']),
                        _buildInfoSection('Side Effects', data['sideEffects']),
                        _buildInfoSection('Warnings', data['warnings']),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: ElevatedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 30,
                      vertical: 12,
                    ),
                  ),
                  child: const Text('Close'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildInfoSection(String title, String content) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          content != 'N/A' ? content : 'No information available',
          style: const TextStyle(fontSize: 14),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Medicine Scanner',
            style: TextStyle(fontWeight: FontWeight.bold)),
        elevation: 0,
        backgroundColor: Theme.of(context).primaryColor,
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Theme.of(context).primaryColor.withOpacity(0.1),
              Colors.white,
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 40),
              // Hero Image or Icon
              Icon(
                Icons.medical_services_rounded,
                size: 100,
                color: Theme.of(context).primaryColor,
              ),
              const SizedBox(height: 20),
              const Text(
                'Scan Your Medicine',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  'Take a photo or upload an image of your medicine to get detailed information',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    color: Colors.grey,
                  ),
                ),
              ),
              const SizedBox(height: 40),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildActionButton(
                    icon: Icons.camera_alt,
                    label: 'Take Photo',
                    onPressed: () => _processImage(ImageSource.camera),
                  ),
                  _buildActionButton(
                    icon: Icons.photo_library,
                    label: 'Upload Image',
                    onPressed: () => _processImage(ImageSource.gallery),
                  ),
                ],
              ),
              if (recognizedText.isNotEmpty) ...[
                const SizedBox(height: 40),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 20),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.grey.withOpacity(0.1),
                        spreadRadius: 1,
                        blurRadius: 10,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Extracted Text:',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        recognizedText,
                        style: const TextStyle(fontSize: 14),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) {
    return Container(
      width: 150,
      height: 150,
      child: Card(
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(15),
        ),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(15),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 40,
                color: Theme.of(context).primaryColor,
              ),
              const SizedBox(height: 12),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    textRecognizer.close();
    super.dispose();
  }
} 