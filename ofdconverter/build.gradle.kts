plugins {
    java
}

repositories { mavenCentral() }

dependencies {
    implementation("org.ofdrw:ofdrw-converter:2.3.7")
}

tasks.register<Copy>("copyDist") {
    dependsOn(tasks.jar)
    from(tasks.jar)
    from(configurations.runtimeClasspath)
    into(layout.buildDirectory.dir("dist/lib"))
}
