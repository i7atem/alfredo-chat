import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/app_data_service.dart';
import '../services/app_theme.dart';

class CreatePostScreen extends StatefulWidget {
  const CreatePostScreen({super.key, required this.english});
  final bool english;
  @override
  State<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends State<CreatePostScreen> {
  final _text = TextEditingController();
  final _picker = ImagePicker();
  XFile? _image;
  bool _saving = false;
  String tr(String ar, String en) => widget.english ? en : ar;

  Future<void> chooseImage() async {
    try {
      final image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 82,
        maxWidth: 1800,
      );
      if (image != null && mounted) setState(() => _image = image);
    } catch (e) {
      if (mounted) _notice(e.toString());
    }
  }

  void _notice(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> publish() async {
    if (_text.text.trim().isEmpty && _image == null) {
      _notice(tr('أضف نصاً أو صورة قبل النشر.', 'Add text or a photo before publishing.'));
      return;
    }
    setState(() => _saving = true);
    try {
      String? mediaUrl;
      if (_image != null) {
        final userId = Supabase.instance.client.auth.currentUser!.id;
        final bytes = await _image!.readAsBytes();
        final extension = _image!.name.split('.').last.toLowerCase();
        final safeExtension = ['jpg', 'jpeg', 'png', 'webp'].contains(extension) ? extension : 'jpg';
        final path = '$userId/${DateTime.now().microsecondsSinceEpoch}.$safeExtension';
        await Supabase.instance.client.storage.from('post-media').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: _image!.mimeType ?? 'image/jpeg',
            upsert: false,
          ),
        );
        mediaUrl = Supabase.instance.client.storage.from('post-media').getPublicUrl(path);
      }
      await AppDataService.instance.createPost(_text.text, mediaUrl: mediaUrl);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) _notice(e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: widget.english ? TextDirection.ltr : TextDirection.rtl,
    child: Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        title: Text(tr('إنشاء منشور', 'Create post')),
        actions: [
          TextButton(
            onPressed: _saving ? null : publish,
            child: Text(tr('نشر', 'Publish'), style: TextStyle(color: Theme.of(context).colorScheme.secondary, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          TextField(
            controller: _text,
            minLines: 4,
            maxLines: 9,
            maxLength: 3000,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: tr('ماذا تريد أن تشارك مع المجتمع؟', 'What would you like to share with the community?'),
              filled: true,
              fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 12),
          if (_image != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image.file(
                File(_image!.path),
                height: 230,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  height: 110,
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  alignment: Alignment.center,
                  child: Text(tr('تم اختيار الصورة', 'Photo selected'), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                ),
              ),
            ),
          OutlinedButton.icon(
            onPressed: _saving ? null : chooseImage,
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: Text(_image == null ? tr('إضافة صورة', 'Add photo') : tr('تغيير الصورة', 'Change photo')),
            style: OutlinedButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.secondary, side: BorderSide(color: Theme.of(context).colorScheme.secondary.withOpacity(.5))),
          ),
          if (_image != null)
            TextButton.icon(
              onPressed: _saving ? null : () => setState(() => _image = null),
              icon: const Icon(Icons.delete_outline),
              label: Text(tr('إزالة الصورة', 'Remove photo')),
            ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: _saving ? null : publish,
            style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.primary, padding: const EdgeInsets.symmetric(vertical: 15)),
            child: _saving
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(tr('نشر المنشور', 'Publish post')),
          ),
        ],
      ),
    ),
  );
}
