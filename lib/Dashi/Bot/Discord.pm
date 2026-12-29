package Dashi::Bot::Discord;
use 5.40.0;

use AnyEvent::Discord;
use Function::Parameters;
use Function::Return;

use Dashi::AnyEvent::Discord;
use Dashi::Bot;
use Dashi::Bot::Discord::Ready;
use Dashi::Bot::Discord::MessageCreate;
use Dashi::Bot::Discord::MessageUpdate;
use Dashi::Bot::Discord::PresenceUpdate;
use Dashi::Logger;

use Types::Standard -types;

=head1 NAME

  Dashi::Bot::Discord

=head1 DESCRIPTION

  Dashi::Bot::Discord is a discord bot starter.

=head1 SYNOPSIS

  my $bot = Dashi::Bot::Discord->new({
      token => $token,
  });
  $bot->run;

  # detect start/stop of games that members are playing.
  # requires "Presence Intent" on the discord developer portal.
  my $bot = Dashi::Bot::Discord->new({
      token            => $token,
      track_activities => 1,
      on_game_start    => sub ($client, $guild_id, $user_id, $activity) { ... },
      on_game_stop     => sub ($client, $guild_id, $user_id, $activity) { ... },
  });

=cut

use constant {
    "Dashi::Entity::CommunicationEmitter"  => InstanceOf['Dashi::Entity::CommunicationEmitter'],
    "Dashi::Entity::CommunicationReceiver" => InstanceOf['Dashi::Entity::CommunicationReceiver']
};

=head1 CONSTRUCTOR AND STARTUP

=head2 new

  create and return a new discord bot object.

=cut

method new($class: %args) :Return(InstanceOf['Dashi::Bot::Discord']) {
    return bless {%args}, $class;
};

=head1 METHODS

=head2 run

  setup event handler and launch discord bot.

=cut

method run() {
    my $api_version = $self->{api_version} || 10;
    my $intents = $self->{intents};
    if ($self->{track_activities}) {
        # GUILD_PRESENCES is a privileged intent, enable only when requested.
        $intents ||= (1 << 0) | (1 << 9) | (1 << 15); # GUILD | GUILD_MESSAGES | MESSAGE_CONTENT
        $intents |= (1 << 8);                         # GUILD_PRESENCES
    }
    my $bot = AnyEvent::Discord->new({
        token       => $self->{token},
        api_version => $api_version,
        intents     => $intents,
        base_url    => sprintf("https://discord.com/api/v%s", $api_version),
    });

    $bot->{talk}      = fun($receiver) { $self->_talk($receiver) };
    $bot->{logger}     = $self->{logger};
    $bot->{playlist}   = $self->{playlist};
    $bot->{activities} = $self->{activities};

    $bot->on('ready'          => \&Dashi::Bot::Discord::Ready::ready );
    $bot->on('message_create' => \&Dashi::Bot::Discord::MessageCreate::message_create );
    $bot->on('message_update' => \&Dashi::Bot::Discord::MessageUpdate::message_update );

    if ($self->{track_activities}) {
        $bot->{on_game_start} = $self->{on_game_start};
        $bot->{on_game_stop}  = $self->{on_game_stop};
        $bot->on('guild_create'    => \&Dashi::Bot::Discord::PresenceUpdate::guild_create );
        $bot->on('presence_update' => \&Dashi::Bot::Discord::PresenceUpdate::presence_update );
    }

    $bot->connect();
    AnyEvent->condvar->recv;

    return $bot;
};


=head1 PRIVATE METHODS

=head2 _talk

  shortcut of Dashi::Bot#talk
  if command_router is set, use it.

=cut

sub _talk {
    my $self     = shift;
    my $receiver = shift;
    my $command_router = $self->{di}->{command_router};
    return Dashi::Bot->talk(
        $receiver,
        ($command_router ? $command_router : ())
    );
}

=head1 SEE ALSO

L<AnyEvent::Discord>

=cut
