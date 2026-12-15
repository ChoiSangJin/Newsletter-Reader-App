# ML Kit discovers these registrars by class name and invokes their no-arg
# constructors reflectively when the app process starts.
-keep,allowoptimization class com.google.mlkit.** implements com.google.firebase.components.ComponentRegistrar {
    public <init>();
}
