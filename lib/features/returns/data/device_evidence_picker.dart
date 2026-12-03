import 'package:image_picker/image_picker.dart';

import '../domain/entities/return_draft.dart';

class DeviceEvidencePicker implements ReturnEvidencePicker {
  const DeviceEvidencePicker();
  @override
  Future<ReturnEvidence?> pick(EvidenceSource source) async {
    final picker = ImagePicker();
    final file = source == EvidenceSource.video
        ? await picker.pickVideo(source: ImageSource.gallery)
        : await picker.pickImage(
            source: source == EvidenceSource.camera
                ? ImageSource.camera
                : ImageSource.gallery,
            requestFullMetadata: false,
          );
    if (file == null) return null;
    return ReturnEvidence(
      path: file.path,
      name: file.name,
      bytes: await file.length(),
      video: source == EvidenceSource.video,
    );
  }
}
