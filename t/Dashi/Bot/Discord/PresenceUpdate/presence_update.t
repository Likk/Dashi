use 5.40.0;
use Test2::V0;
use Test2::Tools::Spec;

use AnyEvent::Discord;
use Dashi::Bot::Discord::PresenceUpdate;

my $game = sub {
    my ($name, $app_id) = @_;
    return +{ name => $name, type => 0, defined $app_id ? (application_id => $app_id) : () };
};

describe 'about Dashi::Bot::Discord::PresenceUpdate' => sub {
    my ($client, @calls);

    before_each setup => sub {
        @calls  = ();
        $client = AnyEvent::Discord->new({ token => 'dummy' });
        $client->{on_game_start} = sub { push @calls, ['start', @_[1, 2], $_[3]->{name}] };
        $client->{on_game_stop}  = sub { push @calls, ['stop',  @_[1, 2], $_[3]->{name}] };
    };

    my $update = sub {
        my ($status, @activities) = @_;
        Dashi::Bot::Discord::PresenceUpdate::presence_update($client, {
            guild_id   => 'g1',
            user       => { id => 'u1' },
            status     => $status,
            activities => [@activities],
        });
    };

    it 'detects game start and stop' => sub {
        $update->('online', $game->('Foo', 1));
        $update->('online', $game->('Foo', 1));    # no change
        $update->('online');

        is \@calls, [
            ['start', 'g1', 'u1', 'Foo'],
            ['stop',  'g1', 'u1', 'Foo'],
        ];
        ok !exists $client->{member_games}->{g1}->{u1}, 'state is cleared';
    };

    it 'detects switching games' => sub {
        $update->('online', $game->('Foo', 1));
        @calls = ();
        $update->('online', $game->('Bar', 2));

        is \@calls, [
            ['start', 'g1', 'u1', 'Bar'],
            ['stop',  'g1', 'u1', 'Foo'],
        ];
    };

    it 'ignores non playing activities' => sub {
        $update->('online', { name => 'Spotify', type => 2 }, { name => 'Custom', type => 4 });
        is \@calls, [];
    };

    it 'treats going offline as game stop' => sub {
        $update->('online', $game->('Foo'));
        @calls = ();
        $update->('offline');
        is \@calls, [['stop', 'g1', 'u1', 'Foo']];
    };

    it 'takes in presences of guild_create' => sub {
        my $ret = Dashi::Bot::Discord::PresenceUpdate::guild_create($client, {
            id        => 'g2',
            presences => [{ user => { id => 'u2' }, status => 'online', activities => [$game->('Baz')] }],
        });
        ok $ret;
        is \@calls, [['start', 'g2', 'u2', 'Baz']];
    };

    it 'ignores a presence without guild_id or user id' => sub {
        ok !Dashi::Bot::Discord::PresenceUpdate::presence_update($client, { user => { id => 'u1' }, status => 'online' });
        ok !Dashi::Bot::Discord::PresenceUpdate::presence_update($client, { guild_id => 'g1', status => 'online' });
    };
};

done_testing();
