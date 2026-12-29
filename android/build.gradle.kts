allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)

    // device_info_plus 13.2.0 assumes AGP 9's built-in Kotlin is always enabled.
    // Flutter sets android.builtInKotlin=false, so apply the Kotlin plugin
    // explicitly to keep its Kotlin sources compiled.
    val builtInKotlin =
        rootProject.findProperty("android.builtInKotlin")?.toString()?.toBoolean() ?: true
    if (name == "device_info_plus" && !builtInKotlin) {
        pluginManager.apply("org.jetbrains.kotlin.android")
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
