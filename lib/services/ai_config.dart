class AiConfig {
  static const String defaultApiKey = 'AQ.Ab8RN6K2dlE4vxtJd8UPw3DV_1M4QagZsb3RphBHQho2FhEghw';
  static const String defaultModel = 'gemini-3.5-flash-lite';

  static String resolveApiKey(String? explicitKey) {
    if (explicitKey != null && explicitKey.isNotEmpty) {
      return explicitKey;
    }
    const envKey = String.fromEnvironment('GEMINI_API_KEY', defaultValue: '');
    if (envKey.isNotEmpty) {
      return envKey;
    }
    return defaultApiKey;
  }

  static String resolveModel(String? explicitModel) {
    if (explicitModel != null && explicitModel.isNotEmpty) {
      return explicitModel;
    }
    return const String.fromEnvironment('GEMINI_MODEL', defaultValue: defaultModel);
  }
}