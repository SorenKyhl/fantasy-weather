import com.android.build.api.artifact.ScopedArtifact
import com.android.build.api.variant.LibraryAndroidComponentsExtension
import com.android.build.api.variant.ScopedArtifacts
import org.objectweb.asm.ClassReader
import org.objectweb.asm.ClassWriter
import org.objectweb.asm.Opcodes
import org.objectweb.asm.tree.ClassNode
import org.objectweb.asm.tree.InsnNode
import org.objectweb.asm.tree.MethodInsnNode
import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream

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
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

// audioplayers_android 5.3.0 changes the phone's communication route even
// with focus none, speaker false and mode normal. Patch only this library's
// compiled output. See app/docs/android-renderer.md before changing versions.
abstract class GameAudio : DefaultTask() {
    @get:Classpath abstract val jars: ListProperty<RegularFile>
    @get:Classpath abstract val directories: ListProperty<Directory>
    @get:OutputFile abstract val output: RegularFileProperty

    private fun mediaOnly(bytes: ByteArray, handler: String): ByteArray {
        val type = ClassNode()
        ClassReader(bytes).accept(type, 0)
        val method = type.methods.singleOrNull { it.name == handler }
        val site = "audioplayers_android ${type.name}.$handler"
        checkNotNull(method) { "$site missing or overloaded. Review the game audio patch." }
        val setters = setOf("setMode(I)V", "setSpeakerphoneOn(Z)V")
        val calls = method.instructions.toArray().filterIsInstance<MethodInsnNode>().filter {
            it.opcode == Opcodes.INVOKEVIRTUAL && it.owner == "android/media/AudioManager" &&
                it.name + it.desc in setters
        }
        val found = calls.map { it.name + it.desc }
        check(found.size == 2 && found.toSet() == setters) {
            "$site expected one call to each of $setters, found $found. Review the game audio patch."
        }
        for (call in calls) {
            // Both void setters consume one receiver and one single-slot argument.
            method.instructions.set(call, InsnNode(Opcodes.POP2))
        }
        val writer = ClassWriter(0)
        type.accept(writer)
        return writer.toByteArray()
    }

    @TaskAction fun patch() {
        // Check the complete class set in one task. A per-class callback
        // alone would silently miss a deleted or renamed class.
        val targets = mutableMapOf(
            "xyz/luan/audioplayers/AudioplayersPlugin.class" to "globalMethodHandler",
            "xyz/luan/audioplayers/player/WrappedPlayer.class" to "updateAudioContext"
        )
        ZipOutputStream(output.get().asFile.outputStream().buffered()).use { zip ->
            fun add(name: String, bytes: ByteArray) {
                val handler = targets.remove(name)
                zip.putNextEntry(ZipEntry(name).apply { time = 0L })
                zip.write(if (handler == null) bytes else mediaOnly(bytes, handler))
                zip.closeEntry()
            }
            for (dir in directories.get()) {
                val root = dir.asFile
                root.walkTopDown().filter { it.isFile }.sorted().forEach {
                    add(it.relativeTo(root).invariantSeparatorsPath, it.readBytes())
                }
            }
            for (jar in jars.get()) {
                ZipFile(jar.asFile).use { input ->
                    input.entries().asSequence().filterNot { it.isDirectory }.forEach { entry ->
                        add(entry.name, input.getInputStream(entry).use { it.readBytes() })
                    }
                }
            }
        }
        check(targets.isEmpty()) {
            "audioplayers_android missing ${targets.keys}. Review the game audio patch."
        }
    }
}

project(":audioplayers_android") {
    // The Gradle project version is a placeholder. Read the plugin that
    // Flutter actually resolved, even when using a local dependency override.
    val spec = providers.fileContents(layout.projectDirectory.file("../pubspec.yaml")).asText.get()
    val pluginVersion = spec.lineSequence().singleOrNull { it.startsWith("version:") }
        ?.substringAfter(':')?.trim()
    check(pluginVersion == "5.3.0") {
        "Expected audioplayers_android 5.3.0, found $pluginVersion. Review the game audio patch."
    }
    afterEvaluate {
        check(pluginManager.hasPlugin("com.android.library")) {
            "audioplayers_android no longer builds as an Android library. Review the game audio patch."
        }
    }
    pluginManager.withPlugin("com.android.library") {
        extensions.getByType<LibraryAndroidComponentsExtension>().onVariants { variant ->
            val name = variant.name.replaceFirstChar { it.uppercase() }
            val patch = tasks.register<GameAudio>("patchGameAudio$name")
            variant.artifacts.forScope(ScopedArtifacts.Scope.PROJECT).use(patch).toTransform(
                ScopedArtifact.CLASSES, GameAudio::jars, GameAudio::directories, GameAudio::output
            )
        }
    }
}
