#pragma once

// Both are called by Resources/media-bridge.pl as Perl XSUBs; the arguments are ignored.
// ni_stream: prints one JSON line per Now Playing change to stdout, forever.
// ni_send:   sends one command from env NI_CMD (MediaRemote command number, or "seek" with NI_ARG seconds), then exits.
void ni_stream(void *perl, void *cv);
void ni_send(void *perl, void *cv);
