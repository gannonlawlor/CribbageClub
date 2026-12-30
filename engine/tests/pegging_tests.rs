//! Pegging points at the end of a count: 2 for 31, 1 for a Go, 1 for the last
//! card of the hand, and never more than one of them.

use std::collections::HashMap;

use cribbage_engine::ai::ai_player::{process_ai_actions, AIDifficulty};
use cribbage_engine::card::{Card, Rank, Suit};
use cribbage_engine::error::EngineError;
use cribbage_engine::game_action::GameAction;
use cribbage_engine::game_engine::GameEngine;
use cribbage_engine::game_history::GameHistoryEvent;
use cribbage_engine::game_stage::GameStage;
use cribbage_engine::game_state::GameState;
use cribbage_engine::player::Player;
use rand::rngs::StdRng;
use rand::{Rng, SeedableRng};

/// Cards by rank, with suits handed out in turn so that none repeat.
fn cards(ranks: &[Rank], suit: Suit) -> Vec<Card> {
    ranks.iter().map(|&r| Card::new(r, suit)).collect()
}

/// A stored game in the middle of pegging. p1 deals, `turn` is to act.
fn pegging_state(p1: &[Rank], p2: &[Rank], pile: &[Rank], turn: &str) -> GameState {
    let mut state = GameState::new("g", vec![Player::new("p1", "P1"), Player::new("p2", "P2")]);
    state.stage = GameStage::Pegging;
    state.players[0].hand = cards(p1, Suit::Clubs);
    state.players[1].hand = cards(p2, Suit::Hearts);
    state.played_cards = cards(pile, Suit::Spades);
    state.pegging_count = state
        .played_cards
        .iter()
        .map(|c| c.pegging_value() as i32)
        .sum();
    state.cut_card = Some(Card::new(Rank::King, Suit::Diamonds));
    state.crib = cards(
        &[Rank::Two, Rank::Four, Rank::Six, Rank::Eight],
        Suit::Diamonds,
    );
    state.hands_for_counting = HashMap::from([
        (
            "p1".to_string(),
            cards(
                &[Rank::Ace, Rank::Three, Rank::Nine, Rank::Queen],
                Suit::Diamonds,
            ),
        ),
        (
            "p2".to_string(),
            cards(
                &[Rank::Ace, Rank::Three, Rank::Nine, Rank::Queen],
                Suit::Hearts,
            ),
        ),
    ]);
    state.current_player_id = Some(turn.into());
    state
}

/// Restores through JSON, the way the server and app load stored games.
fn restore(state: &GameState) -> GameEngine {
    let json = serde_json::to_string(state).unwrap();
    GameEngine::restore(serde_json::from_str(&json).unwrap()).unwrap()
}

fn play(engine: &mut GameEngine, id: &str, rank: Rank) -> GameState {
    let card = *engine
        .current_state()
        .players
        .iter()
        .find(|p| p.id == id)
        .unwrap()
        .hand
        .iter()
        .find(|c| c.rank == rank)
        .unwrap();
    engine
        .apply_action(GameAction::PlayCard {
            player_id: id.into(),
            card,
        })
        .unwrap()
}

fn go(engine: &mut GameEngine, id: &str) -> GameState {
    try_go(engine, id).unwrap()
}

fn try_go(engine: &mut GameEngine, id: &str) -> Result<GameState, EngineError> {
    engine.apply_action(GameAction::Go {
        player_id: id.into(),
    })
}

fn scores(state: &GameState) -> [i32; 2] {
    [state.players[0].score, state.players[1].score]
}

/// Points and reason of the most recent card.
fn last_play(state: &GameState) -> (i32, Option<String>) {
    state
        .history
        .iter()
        .rev()
        .find_map(|e| match e {
            GameHistoryEvent::CardPlayed {
                points_scored,
                scoring_reason,
                ..
            } => Some((*points_scored, scoring_reason.clone())),
            _ => None,
        })
        .unwrap()
}

fn winner(state: &GameState) -> Option<(&str, i32)> {
    state.history.iter().find_map(|e| match e {
        GameHistoryEvent::GameEnded {
            winner_player_id,
            final_score,
        } => Some((winner_player_id.as_str(), *final_score)),
        _ => None,
    })
}

fn pegging_ended(state: &GameState) -> bool {
    matches!(state.history.last(), Some(GameHistoryEvent::PeggingEnded))
}

// ── Last card ─────────────────────────────────────────────────────────

#[test]
fn last_card_scores_one() {
    let mut engine = restore(&pegging_state(&[Rank::Four], &[], &[Rank::King], "p1"));
    let state = play(&mut engine, "p1", Rank::Four);
    assert_eq!(scores(&state), [1, 0]);
    assert_eq!(last_play(&state), (1, Some("Last card".into())));
    assert_eq!(state.stage, GameStage::Counting);
    assert!(pegging_ended(&state));
}

#[test]
fn thirty_one_as_the_last_card_scores_two_only() {
    let mut engine = restore(&pegging_state(
        &[Rank::Ace],
        &[],
        &[Rank::King, Rank::Queen, Rank::Jack],
        "p1",
    ));
    let state = play(&mut engine, "p1", Rank::Ace);
    assert_eq!(scores(&state), [2, 0]);
    assert_eq!(last_play(&state), (2, Some("Thirty-one".into())));
    assert_eq!(state.stage, GameStage::Counting);
}

#[test]
fn last_card_adds_to_what_the_card_scores() {
    for (pile, card, points, reason) in [
        (vec![Rank::King], Rank::Five, 3, "Fifteen, last card"),
        (
            vec![Rank::King, Rank::Nine],
            Rank::Nine,
            3,
            "Pair, last card",
        ),
        (
            vec![Rank::Six, Rank::Eight],
            Rank::Seven,
            4,
            "Run of 3, last card",
        ),
        (
            vec![Rank::Five, Rank::Five],
            Rank::Five,
            9,
            "Fifteen, three of a kind, last card",
        ),
    ] {
        let mut engine = restore(&pegging_state(&[card], &[], &pile, "p1"));
        let state = play(&mut engine, "p1", card);
        assert_eq!(last_play(&state), (points, Some(reason.into())));
        assert_eq!(scores(&state), [points, 0]);
    }
}

#[test]
fn reason_names_every_part_of_the_score() {
    let mut engine = restore(&pegging_state(
        &[Rank::Five, Rank::King],
        &[Rank::King],
        &[Rank::Four, Rank::Six],
        "p1",
    ));
    let state = play(&mut engine, "p1", Rank::Five);
    assert_eq!(last_play(&state), (5, Some("Fifteen, run of 3".into())));
}

// ── Thirty-one ────────────────────────────────────────────────────────

#[test]
fn thirty_one_scores_two_and_the_gos_after_it_score_nothing() {
    let mut engine = restore(&pegging_state(
        &[Rank::Ace, Rank::Four],
        &[Rank::Two],
        &[Rank::King, Rank::Queen, Rank::Jack],
        "p1",
    ));
    let state = play(&mut engine, "p1", Rank::Ace);
    assert_eq!(scores(&state), [2, 0]);
    // The table still shows 31 until both players have passed.
    assert_eq!(state.pegging_count, 31);

    go(&mut engine, "p2");
    let state = go(&mut engine, "p1");
    assert_eq!(scores(&state), [2, 0]);
    assert_eq!(state.pegging_count, 0);
    assert!(state.played_cards.is_empty());
    assert_eq!(state.current_player_id.as_deref(), Some("p2"));
    assert!(state.history.iter().all(|e| !matches!(
        e,
        GameHistoryEvent::GoAnnounced { points_scored, .. } if *points_scored != 0
    )));
}

/// Games stored by the previous engine can sit at 31, before or after the
/// first Go.
#[test]
fn stored_games_at_thirty_one_carry_on() {
    for already_gone in [false, true] {
        let turn = if already_gone { "p1" } else { "p2" };
        let mut stored = pegging_state(
            &[Rank::Four],
            &[Rank::Two],
            &[Rank::King, Rank::Queen, Rank::Jack, Rank::Ace],
            turn,
        );
        stored.last_play_was_go = already_gone;
        stored.players[0].score = 2;

        let mut engine = restore(&stored);
        if !already_gone {
            go(&mut engine, "p2");
        }
        let state = go(&mut engine, "p1");
        assert_eq!(scores(&state), [2, 0]);
        assert_eq!(state.pegging_count, 0);

        play(&mut engine, "p2", Rank::Two);
        let state = play(&mut engine, "p1", Rank::Four);
        assert_eq!(scores(&state), [3, 0]);
        assert_eq!(state.stage, GameStage::Counting);
    }
}

#[test]
fn bots_pass_a_stored_thirty_one() {
    for difficulty in [
        AIDifficulty::Basic,
        AIDifficulty::Medium,
        AIDifficulty::Hard,
    ] {
        let mut engine = restore(&pegging_state(
            &[Rank::Four],
            &[Rank::Two],
            &[Rank::King, Rank::Queen, Rank::Jack, Rank::Ace],
            "p2",
        ));
        let state = process_ai_actions(&mut engine, "p2", difficulty, 10).unwrap();
        assert_eq!(state.current_player_id.as_deref(), Some("p1"));
        assert_eq!(state.pegging_count, 31);
        go(&mut engine, "p1");
        let state = process_ai_actions(&mut engine, "p2", difficulty, 10).unwrap();
        assert_eq!(state.pegging_count, 2);
        assert_eq!(scores(&state), [0, 0]);
    }
}

// ── Go ────────────────────────────────────────────────────────────────

#[test]
fn go_scores_one_for_the_player_who_laid_the_last_card() {
    let mut engine = restore(&pegging_state(
        &[Rank::Seven, Rank::King],
        &[Rank::Nine],
        &[Rank::King, Rank::Ten],
        "p1",
    ));
    play(&mut engine, "p1", Rank::Seven);
    let state = go(&mut engine, "p2");
    assert_eq!(scores(&state), [0, 0]);
    let state = go(&mut engine, "p1");
    assert_eq!(scores(&state), [1, 0]);
    assert_eq!(state.pegging_count, 0);
    assert_eq!(state.current_player_id.as_deref(), Some("p2"));
}

#[test]
fn a_player_continuing_alone_scores_one_go() {
    let mut engine = restore(&pegging_state(
        &[Rank::Four, Rank::Two, Rank::King],
        &[Rank::Nine],
        &[Rank::King, Rank::Eight, Rank::Five],
        "p2",
    ));
    go(&mut engine, "p2");
    play(&mut engine, "p1", Rank::Four);
    go(&mut engine, "p2");
    play(&mut engine, "p1", Rank::Two);
    go(&mut engine, "p2");
    let state = go(&mut engine, "p1");
    assert_eq!(scores(&state), [1, 0]);
    assert_eq!(state.current_player_id.as_deref(), Some("p2"));

    // The next count belongs to the same two players and ends on the last card.
    play(&mut engine, "p2", Rank::Nine);
    let state = play(&mut engine, "p1", Rank::King);
    assert_eq!(scores(&state), [2, 0]);
}

#[test]
fn a_player_with_no_cards_left_passes_and_scores_nothing() {
    let mut engine = restore(&pegging_state(
        &[Rank::King, Rank::Queen, Rank::Nine],
        &[],
        &[Rank::Five],
        "p1",
    ));
    play(&mut engine, "p1", Rank::King);
    go(&mut engine, "p2");
    play(&mut engine, "p1", Rank::Queen);
    go(&mut engine, "p2");
    let state = go(&mut engine, "p1");
    // 15 for 2, then a Go at 25.
    assert_eq!(scores(&state), [3, 0]);
    assert_eq!(state.current_player_id.as_deref(), Some("p2"));

    let state = go(&mut engine, "p2");
    assert_eq!(state.current_player_id.as_deref(), Some("p1"));
    let state = play(&mut engine, "p1", Rank::Nine);
    assert_eq!(scores(&state), [4, 0]);
    assert_eq!(state.stage, GameStage::Counting);
}

#[test]
fn go_with_a_playable_card_is_an_error() {
    // Exactly 31 is playable.
    for (hand, pile) in [
        (
            vec![Rank::King, Rank::Ace],
            vec![Rank::King, Rank::Queen, Rank::Jack],
        ),
        (vec![Rank::King], vec![]),
    ] {
        let mut engine = restore(&pegging_state(&hand, &[Rank::King], &pile, "p1"));
        let before = engine.current_state();
        assert!(matches!(
            try_go(&mut engine, "p1"),
            Err(EngineError::GoWithPlayableCard { .. })
        ));
        assert_eq!(engine.current_state(), before);
    }
}

/// The previous engine accepted a Go from anyone, so a stored game can hold
/// one on an empty count. Passing it on must not score.
#[test]
fn a_stored_illegal_go_on_an_empty_count_scores_nothing() {
    let mut stored = pegging_state(&[], &[Rank::Two], &[], "p1");
    stored.last_play_was_go = true;
    let mut engine = restore(&stored);
    let state = go(&mut engine, "p1");
    assert_eq!(scores(&state), [0, 0]);
    let state = play(&mut engine, "p2", Rank::Two);
    assert_eq!(scores(&state), [0, 1]);
    assert_eq!(state.stage, GameStage::Counting);
}

// ── Winning ───────────────────────────────────────────────────────────

#[test]
fn the_last_card_can_win() {
    let mut stored = pegging_state(&[Rank::Four], &[], &[Rank::King], "p1");
    stored.players[0].score = 120;
    let mut engine = restore(&stored);
    let state = play(&mut engine, "p1", Rank::Four);
    assert_eq!(state.stage, GameStage::GameOver);
    assert_eq!(winner(&state), Some(("p1", 121)));
    assert!(!pegging_ended(&state));
}

#[test]
fn a_go_can_win_and_stops_pegging() {
    let mut stored = pegging_state(
        &[Rank::King],
        &[Rank::Nine],
        &[Rank::King, Rank::Queen, Rank::Five],
        "p2",
    );
    stored.players[0].score = 120;
    let mut engine = restore(&stored);
    go(&mut engine, "p2");
    let state = go(&mut engine, "p1");
    assert_eq!(state.stage, GameStage::GameOver);
    assert_eq!(winner(&state), Some(("p1", 121)));
    assert!(matches!(
        engine.apply_action(GameAction::PlayCard {
            player_id: "p2".into(),
            card: Card::new(Rank::Nine, Suit::Hearts),
        }),
        Err(EngineError::WrongStage { .. })
    ));
}

#[test]
fn thirty_one_does_not_win_from_118() {
    let mut stored = pegging_state(
        &[Rank::Ace, Rank::Four],
        &[Rank::Two],
        &[Rank::King, Rank::Queen, Rank::Jack],
        "p1",
    );
    stored.players[0].score = 118;
    let mut engine = restore(&stored);
    play(&mut engine, "p1", Rank::Ace);
    go(&mut engine, "p2");
    let state = go(&mut engine, "p1");
    assert_eq!(state.stage, GameStage::Pegging);
    assert_eq!(scores(&state), [120, 0]);
}

// ── Whole games ───────────────────────────────────────────────────────

/// Pegging points for the newest card, written apart from the engine's own.
fn expected_card_points(pile: &[Card]) -> i32 {
    let total: i32 = pile.iter().map(|c| c.pegging_value() as i32).sum();
    let mut points = if total == 15 || total == 31 { 2 } else { 0 };
    let newest = pile[pile.len() - 1].rank;
    let same = pile.iter().rev().take_while(|c| c.rank == newest).count() as i32;
    points += same * (same - 1);
    points
        + (3..=pile.len())
            .rev()
            .find(|&n| {
                let mut ranks: Vec<i32> = pile[pile.len() - n..]
                    .iter()
                    .map(|c| c.rank.ordinal() as i32)
                    .collect();
                ranks.sort_unstable();
                ranks.dedup();
                ranks.len() == n && ranks[n - 1] - ranks[0] == n as i32 - 1
            })
            .unwrap_or(0) as i32
}

/// Walks a finished game's history. Every count must end in exactly one of 2
/// for 31, 1 for a Go or 1 for the last card, and the events must add up to
/// the final scores.
fn check_history(state: &GameState) -> [usize; 3] {
    let mut ends = [0; 3];
    let mut totals: HashMap<&str, i32> = HashMap::new();
    let mut pile: Vec<Card> = Vec::new();
    let mut last_player = "";
    let mut plays_left = 0;
    for event in &state.history {
        match event {
            GameHistoryEvent::RoundStarted { .. } => {
                pile.clear();
                plays_left = 8;
            }
            GameHistoryEvent::DeckCut {
                cutting_player_id,
                dealer_scored_nobs: true,
                ..
            } => {
                let dealer = state.players.iter().find(|p| p.id != *cutting_player_id);
                *totals.entry(&dealer.unwrap().id).or_default() += 2;
            }
            GameHistoryEvent::CardPlayed {
                player_id,
                card,
                new_count,
                points_scored,
                scoring_reason,
            } => {
                assert_ne!(pile_count(&pile), 31, "played on without a new count");
                pile.push(*card);
                plays_left -= 1;
                last_player = player_id;
                assert_eq!(*new_count, pile_count(&pile));
                let last_card = plays_left == 0 && *new_count != 31;
                assert_eq!(
                    *points_scored,
                    expected_card_points(&pile) + i32::from(last_card)
                );
                assert_eq!(scoring_reason.is_some(), *points_scored > 0);
                let named = scoring_reason
                    .as_deref()
                    .is_some_and(|r| r.to_lowercase().contains("last card"));
                assert_eq!(named, last_card);
                if *new_count == 31 {
                    ends[0] += 1;
                } else if last_card {
                    ends[2] += 1;
                }
                *totals.entry(player_id).or_default() += points_scored;
            }
            GameHistoryEvent::GoAnnounced {
                player_id,
                points_scored,
            } => {
                if *points_scored > 0 {
                    assert_eq!(*points_scored, 1);
                    assert_eq!(player_id, last_player);
                    assert!(!pile.is_empty() && pile_count(&pile) < 31);
                    ends[1] += 1;
                    pile.clear();
                } else if pile_count(&pile) == 31 && player_id == last_player {
                    pile.clear();
                }
                *totals.entry(player_id).or_default() += points_scored;
            }
            GameHistoryEvent::PeggingEnded => assert_eq!(plays_left, 0),
            GameHistoryEvent::HandCounted {
                player_id,
                total_points,
                ..
            } => *totals.entry(player_id).or_default() += total_points,
            GameHistoryEvent::CribCounted {
                dealer_player_id,
                total_points,
                ..
            } => *totals.entry(dealer_player_id).or_default() += total_points,
            _ => {}
        }
    }
    for player in &state.players {
        assert_eq!(
            totals.get(player.id.as_str()).copied().unwrap_or(0),
            player.score
        );
    }
    ends
}

fn pile_count(pile: &[Card]) -> i32 {
    pile.iter().map(|c| c.pegging_value() as i32).sum()
}

#[test]
fn every_count_in_random_games_ends_in_exactly_one_way() {
    let mut rng = StdRng::seed_from_u64(31);
    let mut ends = [0; 3];
    for _ in 0..200 {
        let mut engine = GameEngine::new(
            "g",
            vec![Player::new("p1", "P1"), Player::new("p2", "P2")],
            None,
        )
        .unwrap();
        let mut state = engine.current_state();
        let mut actions = 0;
        while state.stage != GameStage::GameOver {
            actions += 1;
            assert!(actions < 5000, "game is stuck: {state:?}");
            let player_id = state.current_player_id.clone().unwrap();
            let hand = &state
                .players
                .iter()
                .find(|p| p.id == player_id)
                .unwrap()
                .hand;
            let pick = |rng: &mut StdRng, from: &[Card]| from[rng.gen_range(0..from.len())];
            let action = match state.stage {
                GameStage::DiscardingToCrib => GameAction::DiscardToCrib {
                    card: pick(&mut rng, hand),
                    player_id,
                },
                GameStage::Cutting => GameAction::CutDeck { player_id },
                GameStage::Pegging => {
                    let playable: Vec<Card> = hand
                        .iter()
                        .filter(|c| state.pegging_count + c.pegging_value() as i32 <= 31)
                        .copied()
                        .collect();
                    if playable.is_empty() {
                        GameAction::Go { player_id }
                    } else {
                        assert!(try_go(&mut engine, &player_id).is_err());
                        GameAction::PlayCard {
                            card: pick(&mut rng, &playable),
                            player_id,
                        }
                    }
                }
                _ => {
                    let count = GameAction::CountHand {
                        player_id: player_id.clone(),
                    };
                    match engine.apply_action(count) {
                        Ok(next) => {
                            state = next;
                            continue;
                        }
                        Err(_) => GameAction::CountCrib { player_id },
                    }
                }
            };
            state = engine.apply_action(action).unwrap();
            if state.stage == GameStage::Pegging {
                let left: usize = state.players.iter().map(|p| p.hand.len()).sum();
                assert!(left > 0, "pegging went on with no cards left");
            }
        }
        for (total, n) in ends.iter_mut().zip(check_history(&state)) {
            *total += n;
        }
    }
    assert!(ends.iter().all(|&n| n > 100), "{ends:?}");
}
