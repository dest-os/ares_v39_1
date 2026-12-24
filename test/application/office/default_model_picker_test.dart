import 'package:flutter_test/flutter_test.dart';

import '../../../lib/application/office/default_model_picker.dart';

void main() {
  test('OpenRouter: ücretsiz etiketli model seçilir, ücretliler elenir', () {
    final picked = pickDefaultModel(<String>[
      'openai/gpt-4o',
      'meta-llama/llama-3.3-70b-instruct:free',
      'google/gemini-2.0-flash:free',
    ]);
    expect(picked, endsWith(':free'));
  });

  test('Gemini: models/ öneki atılır ve gömme/ses modelleri seçilmez', () {
    final picked = pickDefaultModel(<String>[
      'models/text-embedding-004',
      'models/gemini-2.5-flash',
      'models/aqa',
    ]);
    expect(picked, 'gemini-2.5-flash');
  });

  test('Groq: whisper ve guard modelleri yerine sohbet modeli seçilir', () {
    final picked = pickDefaultModel(<String>[
      'whisper-large-v3',
      'llama-guard-4-12b',
      'llama-3.3-70b-versatile',
    ]);
    expect(picked, 'llama-3.3-70b-versatile');
  });

  test('uygun model yoksa null döner', () {
    expect(pickDefaultModel(<String>['whisper-large-v3', 'text-embedding-3-small']), isNull);
    expect(pickDefaultModel(<String>[]), isNull);
  });
}
