package com.example;

public class LegacyIllegalArgumentException extends IllegalArgumentException {
  public LegacyIllegalArgumentException(String message) {
    super(message);
  }

  // java.lang.Compiler was removed in Java 21, so this class only compiles for
  // earlier Java versions.
  @SuppressWarnings("removal")
  static void disableJit() {
    Compiler.disable();
  }
}
