import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';

Future<String?> salvarArquivo(Uint8List bytes, String nome) async {
  final nomeSeguro = nome.toLowerCase().endsWith('.pdf') ? nome : '$nome.pdf';
  return FilePicker.platform.saveFile(
    dialogTitle: 'Salvar relatório FinanceCash',
    fileName: nomeSeguro,
    type: FileType.custom,
    allowedExtensions: ['pdf'],
    bytes: bytes,
  );
}