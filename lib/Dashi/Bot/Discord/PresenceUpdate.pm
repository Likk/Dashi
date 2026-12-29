package Dashi::Bot::Discord::PresenceUpdate;
use 5.40.0;

use Function::Parameters;
use Function::Return;

use Types::Standard -types;

use constant {
    "AnyEvent::Discord" => InstanceOf['AnyEvent::Discord'],
    ACTIVITY_TYPE_PLAYING => 0,
};

=encoding utf8

=head1 NAME

  Dashi::Bot::Discord::PresenceUpdate

=head1 DESCRIPTION

  Dashi::Bot::Discord::PresenceUpdate is a presence update event handler of discord bot.
  this provides functions to detect start/stop of games that guild members are playing.

  Discord has no "game started/stopped" event, so the handler compares
  the previous playing activities with the current ones.
  the latest games are stored in C<< $client->{member_games}->{$guild_id}->{$user_id} >>
  as a hash of { $game_key => $activity }.

  if C<< $client->{on_game_start} >> / C<< $client->{on_game_stop} >> are set to code refs,
  they are called as C<< $code->($client, $guild_id, $user_id, $activity) >>.

  NOTE: requires GUILD_PRESENCES intent (privileged intent).
        enable "Presence Intent" on the discord developer portal.
        members who hide their activity are not detected.

=head1 SYNOPSIS

  my $client = AnyEvent::Discord->new({
      token   => $token,
      intents => (1 << 0) | (1 << 8),
  });
  $client->on('presence_update' => \&Dashi::Bot::Discord::PresenceUpdate::presence_update);
  $client->on('guild_create'    => \&Dashi::Bot::Discord::PresenceUpdate::guild_create);

=head1 FUNCTIONS

=head2 presence_update

  detect start/stop of games from the presence of the member.

=cut

fun presence_update(AnyEvent::Discord $client, HashRef $data, @args) :Return(Bool) {
    return _apply($client, $data->{guild_id}, $data);
}

=head2 guild_create

  take in the games that members are already playing when the bot joins the guild.

=cut

fun guild_create(AnyEvent::Discord $client, HashRef $data, @args) :Return(Bool) {
    my $applied = false;
    for my $presence (@{ $data->{presences} || [] }) {
        # presences of GUILD_CREATE have no guild_id, use the guild's id.
        $applied = true if _apply($client, $data->{id}, $presence);
    }
    return $applied;
}

=head1 PRIVATE FUNCTIONS

=head2 _apply

  compare the stored games with the presence, then notify start/stop.
  an offline member is treated as having no games.

=cut

sub _apply {
    my ($client, $guild_id, $presence) = @_;
    my $user_id = $presence->{user}->{id};
    return false unless defined $guild_id && defined $user_id;

    my $status = $presence->{status} // 'offline';
    my $now    = $status eq 'offline' ? {} : _games($presence->{activities});
    my $before = $client->{member_games}->{$guild_id}->{$user_id} // {};

    my @started = map { $now->{$_}    } grep { !exists $before->{$_} } sort keys %$now;
    my @stopped = map { $before->{$_} } grep { !exists $now->{$_}    } sort keys %$before;

    if (%$now) {
        $client->{member_games}->{$guild_id}->{$user_id} = $now;
    }
    else {
        delete $client->{member_games}->{$guild_id}->{$user_id};
    }

    _notify($client, 'start', $guild_id, $user_id, $_) for @started;
    _notify($client, 'stop',  $guild_id, $user_id, $_) for @stopped;
    return true;
}

=head2 _games

  pick up playing activities and index them by game key.

=cut

sub _games {
    my $activities = shift || [];
    return +{
        map  { _game_key($_) => $_ }
        grep { ($_->{type} // -1) == ACTIVITY_TYPE_PLAYING } @$activities
    };
}

=head2 _game_key

  application_id is preferred, because the name may change.

=cut

sub _game_key {
    my $activity = shift;
    return $activity->{application_id} // $activity->{name} // '';
}

=head2 _notify

  log and call the callback of start/stop.

=cut

sub _notify {
    my ($client, $kind, $guild_id, $user_id, $activity) = @_;

    if (my $logger = $client->{logger}) {
        $logger->infof('Game %s: guild=%s user=%s game=%s',
            $kind, $guild_id, $user_id, $activity->{name} // '');
    }
    if (my $callback = $client->{"on_game_$kind"}) {
        $callback->($client, $guild_id, $user_id, $activity);
    }
}

=head1 SEE ALSO

L<https://discord.com/developers/docs/events/gateway-events#presence-update>

=cut

1;
