package cz.foxikiot.sentinel

import android.content.pm.PackageInstaller
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class UpdateTest {
    private val key = setOf("a1")

    @Test fun onlyThisAppSignedByItsKeyAndNewerIsInstalled() {
        assertNull(Update.refusal("app", "app", 2, 1, key, key))
        assertEquals("package", Update.refusal("other", "app", 2, 1, key, key))
        assertEquals("package", Update.refusal(null, "app", 2, 1, key, key))
        assertEquals("signer", Update.refusal("app", "app", 2, 1, setOf("b2"), key))
        assertNull("unreadable: Android decides", Update.refusal("app", "app", 2, 1, emptySet(), key))
        assertEquals("older", Update.refusal("app", "app", 1, 1, key, key))
    }

    @Test fun aFailedInstallationIsSaidAndAWaitingOneIsNot() {
        assertNull(Update.failure(PackageInstaller.STATUS_SUCCESS))
        assertNull(Update.failure(PackageInstaller.STATUS_PENDING_USER_ACTION))
        assertEquals("storage", Update.failure(PackageInstaller.STATUS_FAILURE_STORAGE))
        assertEquals("other", Update.failure(PackageInstaller.STATUS_FAILURE))
    }
}
