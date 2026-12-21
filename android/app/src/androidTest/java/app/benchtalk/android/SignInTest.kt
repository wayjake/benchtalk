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
 * ./gradlew connectedDebugAndroidTest -Pbenchtalk.apiBase=http://localhost:5174, after adb reverse tcp:5174 tcp:5174
 */
@OptIn(ExperimentalTestApi::class)
@RunWith(AndroidJUnit4::class)
class SignInTest {
    // The dev server is on the local network (Android 17); granted before the activity starts.
    // Notifications too, so the app's own ask never covers a screen mid-test.
    @get:Rule(order = 0) val permissions: GrantPermissionRule =
        GrantPermissionRule.grant("android.permission.ACCESS_LOCAL_NETWORK", "android.permission.POST_NOTIFICATIONS")

    @get:Rule(order = 1) val rule = createAndroidComposeRule<MainActivity>()

    private val wait = 20_000L

    private fun exists(tag: String) = rule.onAllNodes(hasTestTag(tag)).fetchSemanticsNodes().isNotEmpty()

    /** From whatever the last test left: signed out, on the Sign in form. */
    private fun startSignedOut() {
        rule.waitUntilAtLeastOneExists(hasTestTag("getStarted") or hasTestTag("email") or hasTestTag("signOut") or hasTestTag("menu"), wait)
        if (exists("signOut")) {
            rule.onNodeWithTag("signOut").performClick()
            rule.waitUntilAtLeastOneExists(hasTestTag("email"), wait)
        } else if (exists("menu")) {
            signOutFromTheMenu()
        }
        if (rule.onAllNodes(hasTestTag("getStarted")).fetchSemanticsNodes().isNotEmpty()) {
            rule.onNodeWithTag("getStarted").performClick()
        }
        rule.waitUntilAtLeastOneExists(hasTestTag("email"), wait)
    }

    /** Both sides keep Sign out in the menu, top right. */
    private fun signOutFromTheMenu() {
        rule.onNodeWithTag("menu").performClick()
        rule.waitUntilAtLeastOneExists(hasTestTag("signOutMenu"), wait)
        rule.onNodeWithTag("signOutMenu").performClick()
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

        // The coach side: Home, then the Schedule and an event's page
        rule.waitUntilAtLeastOneExists(hasTestTag("coachHome"), wait)
        rule.onNodeWithText("Riverside Rockets").assertExists()
        rule.onNodeWithTag("tab-schedule").performClick()
        rule.waitUntilAtLeastOneExists(hasTestTag("staffEvent"), wait)
        rule.onAllNodes(hasTestTag("staffEvent"))[0].performClick()
        rule.waitUntilAtLeastOneExists(hasTestTag("addJob"), wait)
        rule.onNodeWithTag("back").performClick()
        rule.waitUntilAtLeastOneExists(hasTestTag("coachSchedule"), wait)

        // A tab that isn't in the app yet opens on the web
        rule.onNodeWithTag("tab-messages").performClick()
        rule.waitUntilAtLeastOneExists(hasTestTag("openWeb"), wait)
        rule.onNodeWithText("On its way").assertExists()

        signOutFromTheMenu()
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

        // The family side: Schedule first, then the team chat under Messages
        rule.waitUntilAtLeastOneExists(hasTestTag("schedule"), wait)
        rule.onNodeWithTag("tab-messages").performClick()
        rule.waitUntilAtLeastOneExists(hasText("Team chat"), wait)
        rule.onNodeWithText("Team chat").performClick()
        rule.waitUntilAtLeastOneExists(hasTestTag("composer"), wait)
        rule.onNodeWithTag("back").performClick()
        rule.waitUntilAtLeastOneExists(hasTestTag("tab-schedule"), wait)

        // Settings, from the menu, with Delete account and Blocked people (both stores require them)
        rule.onNodeWithTag("menu").performClick()
        rule.waitUntilAtLeastOneExists(hasTestTag("settings"), wait)
        rule.onNodeWithTag("settings").performClick()
        rule.waitUntilAtLeastOneExists(hasTestTag("deleteAccount"), wait)
        rule.onNodeWithTag("blockedPeople").assertExists()
        rule.onNodeWithTag("back").performClick()

        rule.waitUntilAtLeastOneExists(hasTestTag("menu"), wait)
        signOutFromTheMenu()
    }
}
