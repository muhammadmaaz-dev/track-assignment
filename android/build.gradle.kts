allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// Keep Gradle build intermediates outside OneDrive so OneDrive sync never
// creates ReparsePoint placeholders or locks files during builds.
val localAppData: String = System.getenv("LOCALAPPDATA") ?: System.getProperty("java.io.tmpdir")
val projectBuildKey: String = rootProject.projectDir.parentFile.name
val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("$localAppData/flutter_builds/$projectBuildKey")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
