package app.benchtalk.android

import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextClearance
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.rule.GrantPermissionRule
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Signs in for real, against a dev server with the demo team and email off
 * (android/README.md, "Testing"). Build with that server's address:
 * ./gradlew connectedDebugAndroidTest -Pbenchtalk.apiBase=http://10.0.2.2:5174
 */
@OptIn(ExperimentalTestApi::class)
@RunWith(AndroidJUnit4::class)
class SignInTest {
    // The dev server is on the local network (Android 17); granted before the activity starts.
    @get:Rule(order = 0) val localNetwork: GrantPermissionRule = GrantPermissionRule.grant("android.permission.ACCESS_LOCAL_NETWORK")

    @get:Rule(order = 1) val rule = createAndroidComposeRule<MainActivity>()

    private val wait = 20_000L

    /** From whatever the last test left: signed out, on the Sign in form. */
    private fun startSignedOut() {
        rule.waitUntilAtLeastOneExists(hasTestTag("getStarted") or hasTestTag("email") or hasTestTag("signOut"), wait)
        if (rule.onAllNodes(hasTestTag("signOut")).fetchSemanticsNodes().isNotEmpty()) {
            rule.onNodeWithTag("signOut").performClick()
            rule.waitUntilAtLeastOneExists(hasTestTag("email"), wait)
        }
        if (rule.onAllNodes(hasTestTag("getStarted")).fetchSemanticsNodes().isNotEmpty()) {
            rule.onNodeWithTag("getStarted").performClick()
        }
        rule.waitUntilAtLeastOneExists(hasTestTag("email"), wait)
    }

    private fun typeEmail(email: String) {
        rule.onNodeWithTag("email").performTextClearance()
        rule.onNodeWithTag("email").performTextInput(email)
    }

    @Test fun aCoachSignsInWithAPasswordAndOut() {
        startSignedOut()
        typeEmail("coach@demo.benchtalk.app")
        rule.onNodeWithTag("usePassword").performClick()
        rule.onNodeWithTag("password").performTextInput("Testing123")
        rule.onNodeWithTag("submit").performClick()

        rule.waitUntilAtLeastOneExists(hasText("Coaching"), wait)
        rule.onNodeWithText("Hi, Sam").assertExists()
        rule.onNodeWithText("Riverside Rockets").performClick()
        rule.waitUntilAtLeastOneExists(hasTestTag("openWeb"), wait)
        rule.onNodeWithText("On its way").assertExists()
        rule.activityRule.scenario.onActivity { it.onBackPressedDispatcher.onBackPressed() }

        rule.waitUntilAtLeastOneExists(hasTestTag("signOut"), wait)
        rule.onNodeWithTag("signOut").performClick()
        rule.waitUntilAtLeastOneExists(hasTestTag("email"), wait)
    }

    @Test fun aWrongPasswordSaysSoAndStays() {
        startSignedOut()
        typeEmail("coach@demo.benchtalk.app")
        rule.onNodeWithTag("usePassword").performClick()
        rule.onNodeWithTag("password").performTextInput("not-the-password")
        rule.onNodeWithTag("submit").performClick()

        rule.waitUntilAtLeastOneExists(hasTestTag("error"), wait)
        rule.onNodeWithTag("email").assertExists()
    }

    @Test fun aFamilySignsInWithTheEmailedCode() {
        startSignedOut()
        typeEmail("jordan.kim@example.com")
        rule.onNodeWithTag("submit").performClick()

        // A dev server with email off hands back the code (devCode).
        rule.waitUntilAtLeastOneExists(hasTestTag("devCode"), wait)
        rule.onNodeWithText("Check your email").assertExists()
        rule.onNodeWithTag("devCode").performClick()

        rule.waitUntilAtLeastOneExists(hasText("Your family"), wait)
        rule.onNodeWithTag("signOut").performClick()
        rule.waitUntilAtLeastOneExists(hasTestTag("email"), wait)
    }
}
