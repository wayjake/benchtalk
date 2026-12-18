package app.benchtalk.android.screens

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.border
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.DateRange
import androidx.compose.material.icons.filled.Email
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.ShoppingCart
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.autofill.ContentType
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.contentType
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import app.benchtalk.android.BuildConfig
import app.benchtalk.android.api.ApiFailure
import app.benchtalk.android.api.FeatureId
import app.benchtalk.android.app.AppModel
import app.benchtalk.android.design.BtType
import app.benchtalk.android.design.EntryGround
import app.benchtalk.android.design.ErrorBanner
import app.benchtalk.android.design.Heading
import app.benchtalk.android.design.Lockup
import app.benchtalk.android.design.Palette
import app.benchtalk.android.design.PrimaryButton
import app.benchtalk.android.design.QuietButton
import app.benchtalk.android.design.RaisedButton
import app.benchtalk.android.design.SafeContent
import app.benchtalk.android.design.elevation
import app.benchtalk.android.design.fieldFrame
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Signed out: the welcome once per install, then Sign in, then the code. */
@Composable
fun SignedOutFlow(model: AppModel) {
    var welcomed by rememberSaveable { mutableStateOf(model.hasSeenWelcome) }
    // The code step, while one is open: the email it went to, and the dev server's code.
    var codeFor by rememberSaveable { mutableStateOf<String?>(null) }
    var devCode by rememberSaveable { mutableStateOf<String?>(null) }

    val step = when {
        !welcomed -> 0
        codeFor == null -> 1
        else -> 2
    }
    AnimatedContent(step, transitionSpec = { fadeIn() togetherWith fadeOut() }, label = "signedOut") { shown ->
        when (shown) {
            0 -> WelcomeScreen(onStart = {
                model.hasSeenWelcome = true
                welcomed = true
            })
            1 -> SignInScreen(model, onCodeSent = { email, code ->
                devCode = code
                codeFor = email
            })
            else -> CodeEntryScreen(model, email = codeFor.orEmpty(), devCode = devCode, onChangeEmail = { codeFor = null })
        }
    }
    BackHandler(enabled = step == 2) { codeFor = null }
}

/** A scrolling column on the entry ground, with a footer kept at the bottom. */
@Composable
private fun EntryScroll(
    top: (@Composable () -> Unit)? = null,
    footer: @Composable ColumnScope.() -> Unit,
    content: @Composable ColumnScope.() -> Unit,
) {
    Column(
        Modifier
            .fillMaxSize()
            .background(EntryGround)
            .padding(SafeContent),
    ) {
        top?.invoke()
        Column(
            Modifier
                .weight(1f)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 24.dp),
            content = content,
        )
        Column(Modifier.padding(horizontal = 24.dp, vertical = 12.dp), content = footer)
    }
}

// Welcome

private data class Point(val icon: ImageVector, val title: String, val body: String)

/** First run, before anyone has an account: what the app is, for each side. */
@Composable
fun WelcomeScreen(onStart: () -> Unit) {
    val sides = listOf("Parent or player", "Coach or team admin")
    var side by rememberSaveable { mutableIntStateOf(0) }
    val points = if (side == 0) {
        listOf(
            Point(Icons.Filled.Email, "No password to remember", "Type your email, then the code we send you. That's the whole sign-in."),
            Point(Icons.Filled.DateRange, "Answer in one tap", "Going, Maybe or Can't go, right on the schedule."),
            Point(Icons.Filled.Notifications, "Know the moment plans change", "Changes come straight to your phone, with what moved marked."),
        )
    } else {
        listOf(
            Point(Icons.Filled.Person, "Set up in minutes", "Add your players, then invite every family in one send. Siblings link up on their own."),
            Point(Icons.Filled.Share, "Every family hears it", "Parents on the app get a notification, everyone else an email. You see who's read it."),
            Point(Icons.Filled.ShoppingCart, "Fees without the chasing", "Venmo and Zelle payments arrive matched to the family, ready to confirm."),
        )
    }

    EntryScroll(footer = {
        PrimaryButton("Get started", onClick = onStart, modifier = Modifier.testTag("getStarted"))
        StartATeamLink()
    }) {
        Lockup(Modifier.padding(top = 12.dp))
        Text("The new team app", style = BtType.label, color = Palette.coralInk, modifier = Modifier.padding(top = 28.dp))
        Heading("Simple for parents. Quick to set up.", Modifier.padding(top = 6.dp))
        Text(
            "Fast to open, nothing to learn. Your team's schedule, messages and fees in one place.",
            style = BtType.body,
            color = Palette.muted,
            modifier = Modifier.padding(top = 12.dp),
        )
        SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth().padding(top = 24.dp)) {
            sides.forEachIndexed { index, label ->
                SegmentedButton(
                    selected = side == index,
                    onClick = { side = index },
                    shape = SegmentedButtonDefaults.itemShape(index, sides.size),
                    label = { Text(label, style = BtType.label, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                )
            }
        }
        Column(verticalArrangement = Arrangement.spacedBy(20.dp), modifier = Modifier.padding(top = 24.dp, bottom = 12.dp)) {
            points.forEach { point ->
                Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier = Modifier
                            .size(44.dp)
                            .elevation(1, RoundedCornerShape(14.dp))
                            .background(Palette.surface, RoundedCornerShape(14.dp)),
                    ) { Icon(point.icon, contentDescription = null, tint = Palette.coralInk, modifier = Modifier.size(22.dp)) }
                    Column(Modifier.semantics(mergeDescendants = true) {}) {
                        Text(point.title, style = BtType.bodyStrong, color = Palette.ink)
                        Text(point.body, style = BtType.small, color = Palette.muted)
                    }
                }
            }
        }
    }
}

/** "New coach? Start a team": coach sign-up stays on the web for now. */
@Composable
fun StartATeamLink() {
    val context = LocalContext.current
    val model = LocalAppModel.current
    Row(
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth(),
    ) {
        Text("New coach?", style = BtType.small, color = Palette.muted)
        TextButton(onClick = { openWeb(context, model.client.web("user/signup")) }, modifier = Modifier.heightIn(min = 48.dp)) {
            Text("Start a team", style = BtType.label, color = Palette.primary)
        }
    }
}

// Sign in

/**
 * One email field for everyone, with "Use a password" for coaches. Each way
 * shows only while /config turns its feature on.
 */
@Composable
fun SignInScreen(model: AppModel, onCodeSent: (email: String, devCode: String?) -> Unit) {
    val codeOn = model.isOn(FeatureId.AuthEmailCode)
    val passwordOn = model.isOn(FeatureId.AuthPassword)
    var usePassword by rememberSaveable { mutableStateOf<Boolean?>(null) }
    val passwordMode = usePassword ?: !codeOn
    var email by rememberSaveable { mutableStateOf(model.lastEmail) }
    var password by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    val focus = LocalFocusManager.current
    val passwordFocus = remember { FocusRequester() }
    val trimmed = email.trim()

    fun submit() {
        if (busy || trimmed.isEmpty() || (passwordMode && password.isEmpty())) return
        focus.clearFocus()
        busy = true
        error = null
        scope.launch {
            try {
                if (passwordMode) {
                    model.signIn(trimmed, password)
                } else {
                    onCodeSent(trimmed, model.sendEmailCode(trimmed).devCode)
                }
            } catch (failure: ApiFailure) {
                error = failure.message
            } finally {
                busy = false
            }
        }
    }

    EntryScroll(footer = { StartATeamLink() }) {
        Lockup(Modifier.padding(top = 28.dp))
        Heading("Sign in", Modifier.padding(top = 40.dp))

        if (!codeOn && !passwordOn) {
            Text(
                "Signing in isn't available in this version of the app yet.",
                style = BtType.body,
                color = Palette.muted,
                modifier = Modifier.padding(top = 8.dp),
            )
            return@EntryScroll
        }

        Text(
            when {
                passwordMode -> "For coaches and anyone who set a password."
                model.isOn(FeatureId.AuthEmailLink) -> "Use the email your coach has for you. We'll email you a link to tap and a 6-digit code."
                else -> "Use the email your coach has for you. We'll send you a 6-digit code."
            },
            style = BtType.body,
            color = Palette.muted,
            modifier = Modifier.padding(top = 8.dp),
        )

        FieldLabel("Email", Modifier.padding(top = 28.dp))
        Field(
            value = email,
            onValueChange = { email = it },
            placeholder = "you@example.com",
            contentType = if (passwordMode) ContentType.Username else ContentType.EmailAddress,
            keyboard = KeyboardOptions(
                keyboardType = KeyboardType.Email,
                imeAction = if (passwordMode) ImeAction.Next else ImeAction.Send,
                autoCorrectEnabled = false,
            ),
            actions = KeyboardActions(onNext = { passwordFocus.requestFocus() }, onSend = { submit() }),
            modifier = Modifier.padding(top = 8.dp).testTag("email"),
        )

        if (passwordMode) {
            FieldLabel("Password", Modifier.padding(top = 16.dp))
            Field(
                value = password,
                onValueChange = { password = it },
                placeholder = "Password",
                contentType = ContentType.Password,
                keyboard = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Go),
                actions = KeyboardActions(onGo = { submit() }),
                secret = true,
                modifier = Modifier.padding(top = 8.dp).focusRequester(passwordFocus).testTag("password"),
            )
        }

        error?.let { ErrorBanner(it, Modifier.padding(top = 16.dp).testTag("error")) }

        PrimaryButton(
            if (passwordMode) "Sign in" else "Send code",
            onClick = ::submit,
            enabled = trimmed.isNotEmpty() && (!passwordMode || password.isNotEmpty()),
            busy = busy,
            modifier = Modifier.padding(top = 16.dp).testTag("submit"),
        )

        if (passwordMode && codeOn) {
            QuietButton("Email me a code instead", onClick = {
                error = null
                usePassword = false
            }, modifier = Modifier.padding(top = 12.dp))
        } else if (!passwordMode && passwordOn) {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 28.dp)) {
                HorizontalDivider(Modifier.weight(1f), color = Palette.line)
                Text("Coaches", style = BtType.small, color = Palette.subtle, modifier = Modifier.padding(horizontal = 12.dp))
                HorizontalDivider(Modifier.weight(1f), color = Palette.line)
            }
            RaisedButton("Use a password", onClick = {
                error = null
                usePassword = true
            }, modifier = Modifier.padding(top = 16.dp).testTag("usePassword"))
        }
        Spacer(Modifier.height(16.dp))
    }
}

@Composable
private fun FieldLabel(text: String, modifier: Modifier = Modifier) {
    Text(text, style = BtType.label, color = Palette.ink, modifier = modifier)
}

/** A one-line field in BenchTalk's frame, with autofill's content type. */
@Composable
private fun Field(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    contentType: ContentType,
    keyboard: KeyboardOptions,
    actions: KeyboardActions,
    modifier: Modifier = Modifier,
    secret: Boolean = false,
) {
    var focused by remember { mutableStateOf(false) }
    BasicTextField(
        value = value,
        onValueChange = onValueChange,
        singleLine = true,
        textStyle = BtType.body.copy(color = Palette.ink),
        cursorBrush = SolidColor(Palette.primary),
        keyboardOptions = keyboard,
        keyboardActions = actions,
        visualTransformation = if (secret) PasswordVisualTransformation() else androidx.compose.ui.text.input.VisualTransformation.None,
        modifier = modifier
            .fillMaxWidth()
            .onFocusChanged { focused = it.isFocused }
            .semantics {
                this.contentType = contentType
                contentDescription = placeholder
            },
        decorationBox = { inner ->
            Box(Modifier.fieldFrame(focused), contentAlignment = Alignment.CenterStart) {
                if (value.isEmpty()) Text(placeholder, style = BtType.body, color = Palette.subtle)
                inner()
            }
        },
    )
}

// The code

/**
 * Six boxes drawn over one field, so TalkBack reads a single field and
 * autofill can offer a code from the email (the one-time code content type).
 */
@Composable
fun CodeEntryScreen(model: AppModel, email: String, devCode: String?, onChangeEmail: () -> Unit) {
    var code by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var resendIn by remember { mutableIntStateOf(30) }
    var resent by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val codeFocus = remember { FocusRequester() }
    val linkOn = model.isOn(FeatureId.AuthEmailLink)

    LaunchedEffect(resendIn) {
        if (resendIn > 0) {
            delay(1000)
            resendIn -= 1
        }
    }
    LaunchedEffect(Unit) { codeFocus.requestFocus() }

    fun submit(typed: String = code) {
        if (busy || typed.length != 6) return
        busy = true
        error = null
        scope.launch {
            try {
                model.verifyEmailCode(email, typed)
            } catch (failure: ApiFailure) {
                error = failure.message
                code = ""
                codeFocus.requestFocus()
            } finally {
                busy = false
            }
        }
    }

    EntryScroll(
        top = {
            IconButton(onClick = onChangeEmail, modifier = Modifier.padding(start = 8.dp)) {
                Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back", tint = Palette.primary)
            }
        },
        footer = {
            Text(
                "Codes go only to emails on a team's roster. Not getting one? Ask your coach which email they have.",
                style = BtType.small,
                color = Palette.muted,
                textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth(),
            )
        },
    ) {
        Heading("Check your email", Modifier.padding(top = 8.dp))
        Text(
            if (linkOn) "Tap the link in the email on this phone, or enter the 6-digit code we sent to" else "We sent a 6-digit code to",
            style = BtType.body,
            color = Palette.muted,
            modifier = Modifier.padding(top = 8.dp),
        )
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .padding(top = 12.dp)
                .fillMaxWidth()
                .heightIn(min = 52.dp)
                .elevation(1)
                .background(Palette.surface, RoundedCornerShape(14.dp))
                .padding(start = 14.dp, end = 4.dp),
        ) {
            Text(email, style = BtType.bodyStrong, color = Palette.ink, maxLines = 1, overflow = TextOverflow.MiddleEllipsis, modifier = Modifier.weight(1f))
            TextButton(onClick = onChangeEmail, modifier = Modifier.heightIn(min = 48.dp)) {
                Text("Change", style = BtType.label, color = Palette.primary)
            }
        }

        FieldLabel("Code", Modifier.padding(top = 28.dp))
        BasicTextField(
            value = code,
            onValueChange = { typed ->
                val clean = typed.filter(Char::isDigit).take(6)
                code = clean
                if (clean.length == 6) submit(clean)
            },
            singleLine = true,
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.NumberPassword, imeAction = ImeAction.Done),
            keyboardActions = KeyboardActions(onDone = { submit() }),
            cursorBrush = SolidColor(androidx.compose.ui.graphics.Color.Transparent),
            modifier = Modifier
                .padding(top = 8.dp)
                .fillMaxWidth()
                .focusRequester(codeFocus)
                .testTag("code")
                .semantics {
                    contentType = ContentType.SmsOtpCode
                    contentDescription = "Code"
                    stateDescription = if (code.isEmpty()) "Empty" else code.toList().joinToString(" ")
                },
            decorationBox = { inner ->
                Box {
                    // The real field stays, invisible, under the boxes for the keyboard and autofill.
                    Box(Modifier.size(1.dp)) { inner() }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        repeat(6) { index ->
                            val current = index == code.length.coerceAtMost(5)
                            val shape = RoundedCornerShape(14.dp)
                            Box(
                                contentAlignment = Alignment.Center,
                                modifier = Modifier
                                    .weight(1f)
                                    .height(56.dp)
                                    .elevation(1, shape)
                                    .background(Palette.surface, shape)
                                    .border(if (current) 2.dp else 1.dp, if (current) Palette.primary else Palette.field, shape),
                            ) {
                                Text(code.getOrNull(index)?.toString().orEmpty(), style = BtType.codeDigit, color = Palette.ink)
                            }
                        }
                    }
                }
            },
        )
        Text(
            if (linkOn) "The link and code work once and expire in 20 minutes." else "The code works once and expires in 20 minutes.",
            style = BtType.small,
            color = Palette.muted,
            modifier = Modifier.padding(top = 12.dp),
        )

        if (BuildConfig.DEBUG && devCode != null) {
            QuietButton("Use the dev server's code, $devCode", onClick = {
                code = devCode
                submit(devCode)
            }, modifier = Modifier.padding(top = 8.dp).testTag("devCode"))
        }

        error?.let { ErrorBanner(it, Modifier.padding(top = 16.dp).testTag("error")) }

        PrimaryButton("Sign in", onClick = { submit() }, enabled = code.length == 6, busy = busy, modifier = Modifier.padding(top = 24.dp))

        TextButton(
            onClick = {
                error = null
                code = ""
                resendIn = 30
                scope.launch {
                    try {
                        model.sendEmailCode(email)
                        resent = true
                    } catch (failure: ApiFailure) {
                        error = failure.message
                    }
                }
            },
            enabled = resendIn == 0 && !busy,
            modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).padding(top = 12.dp).imePadding(),
        ) {
            Text(
                when {
                    resendIn > 0 -> "No email? Send a new code in 0:%02d".format(resendIn)
                    resent -> "Sent. Send another code"
                    else -> "No email? Send a new code"
                },
                style = BtType.small,
                color = if (resendIn > 0) Palette.subtle else Palette.primary,
            )
        }
    }
}
