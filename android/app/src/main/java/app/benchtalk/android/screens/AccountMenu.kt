package app.benchtalk.android.screens

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ExitToApp
import androidx.compose.material.icons.filled.Menu
import androidx.compose.material.icons.outlined.FamilyRestroom
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material.icons.outlined.SportsSoccer
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.benchtalk.android.api.FeatureId
import app.benchtalk.android.api.Me
import app.benchtalk.android.app.AppModel
import app.benchtalk.android.app.Side
import app.benchtalk.android.design.BtType
import app.benchtalk.android.design.Palette
import kotlinx.coroutines.launch

/**
 * The menu, top right on both sides: Settings, the switch to the other side
 * for someone on both, the legal links and Sign out. While the coach side is
 * off (/config), a family's teams they coach open on the web instead.
 */
@Composable
fun AccountMenu(app: AppModel, me: Me, side: Side, openSettings: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var open by remember { mutableStateOf(false) }
    val config by app.config.collectAsStateWithLifecycle()
    val links = config?.links
    val bothSides = me.staff.isNotEmpty() && me.family.isNotEmpty()
    val coachSideOn = app.isOn(FeatureId.ScheduleOverview)
    Box {
        IconButton(onClick = { open = true }, modifier = Modifier.testTag("menu")) {
            Icon(Icons.Filled.Menu, contentDescription = "Menu", tint = Palette.ink)
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            Text(me.user.name ?: me.user.email, style = BtType.label, color = Palette.muted, modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp))
            if (app.isOn(FeatureId.AccountSettings)) {
                DropdownMenuItem(
                    text = { Text("Settings") },
                    leadingIcon = { Icon(Icons.Outlined.Settings, null) },
                    onClick = { open = false; openSettings() },
                    modifier = Modifier.testTag("settings"),
                )
            }
            if (bothSides && coachSideOn && app.canSwitchSides) {
                if (side == Side.Family) {
                    DropdownMenuItem(
                        text = { Text("Switch to coaching") },
                        leadingIcon = { Icon(Icons.Outlined.SportsSoccer, null) },
                        onClick = { open = false; app.show(Side.Staff) },
                        modifier = Modifier.testTag("switchToCoaching"),
                    )
                } else {
                    DropdownMenuItem(
                        text = { Text("Switch to your family") },
                        leadingIcon = { Icon(Icons.Outlined.FamilyRestroom, null) },
                        onClick = { open = false; app.show(Side.Family) },
                        modifier = Modifier.testTag("switchToFamily"),
                    )
                }
            } else if (side == Side.Family) {
                // The coach side isn't on: each team they coach opens on the web
                me.staff.forEach { team ->
                    DropdownMenuItem(
                        text = { Text("Coach ${team.name}") },
                        leadingIcon = { Icon(Icons.Outlined.SportsSoccer, null) },
                        onClick = { open = false; openWeb(context, app.client.web("dashboard/team/${team.code}")) },
                    )
                }
            }
            HorizontalDivider(color = Palette.line)
            links?.privacy?.let { url -> DropdownMenuItem(text = { Text("Privacy policy") }, onClick = { open = false; openWeb(context, url) }) }
            links?.terms?.let { url -> DropdownMenuItem(text = { Text("Terms") }, onClick = { open = false; openWeb(context, url) }) }
            links?.support?.let { url -> DropdownMenuItem(text = { Text("Help and support") }, onClick = { open = false; openWeb(context, url) }) }
            HorizontalDivider(color = Palette.line)
            DropdownMenuItem(
                text = { Text("Sign out", color = Palette.danger) },
                leadingIcon = { Icon(Icons.AutoMirrored.Filled.ExitToApp, contentDescription = null, tint = Palette.danger) },
                onClick = {
                    open = false
                    scope.launch { app.signOut() }
                },
                modifier = Modifier.testTag("signOutMenu"),
            )
        }
    }
}
