//! Covers the fixed-deck constructor and every score the mobile tutorial
//! teaches (`mobile/lib/features/tutorial/data/`).

use cribbage_engine::analysis::discard_analyzer::analyze_all_discards;
use cribbage_engine::api::simple::{
    engine_apply_action_json, engine_current_state_json, engine_new_with_deck,
    engine_process_ai_json, RustGameEngine,
};
use cribbage_engine::card::{Card, Rank, Suit};
use cribbage_engine::game_action::GameAction;
use cribbage_engine::game_history::GameHistoryEvent;
use cribbage_engine::game_stage::GameStage;
use cribbage_engine::game_state::GameState;
use cribbage_engine::scoring::{
    calculate_hand_score, count_15s, count_flushes, count_nobs, count_pairs, count_runs,
};

fn c(rank: Rank, suit: Suit) -> Card {
    Card::new(rank, suit)
}

fn bot_hand() -> Vec<Card> {
    vec![
        c(Rank::Ace, Suit::Spades),
        c(Rank::Eight, Suit::Diamonds),
        c(Rank::Nine, Suit::Hearts),
        c(Rank::Ten, Suit::Clubs),
        c(Rank::Jack, Suit::Spades),
        c(Rank::King, Suit::Clubs),
    ]
}

fn learner_hand() -> Vec<Card> {
    vec![
        c(Rank::Five, Suit::Hearts),
        c(Rank::Six, Suit::Spades),
        c(Rank::Seven, Suit::Diamonds),
        c(Rank::Eight, Suit::Clubs),
        c(Rank::Queen, Suit::Hearts),
        c(Rank::King, Suit::Diamonds),
    ]
}

fn cut_card() -> Card {
    c(Rank::Four, Suit::Diamonds)
}

/// Same construction as `tutorialDeck` in the mobile app.
fn tutorial_deck() -> Vec<Card> {
    let mut deck = bot_hand();
    deck.extend(learner_hand());
    let cut = cut_card();
    let mut rest = Vec::new();
    for &suit in &Suit::ALL {
        for &rank in &Rank::ALL {
            let card = c(rank, suit);
            if !deck.contains(&card) && card != cut {
                rest.push(card);
            }
        }
    }
    rest.insert(20, cut);
    deck.extend(rest);
    deck
}

fn new_game(deck: &[Card]) -> Result<RustGameEngine, String> {
    engine_new_with_deck(
        "local_tutorial_1".into(),
        "ai_1".into(),
        "Bot".into(),
        "human".into(),
        "Player".into(),
        serde_json::to_string(deck).unwrap(),
    )
}

fn state(engine: &RustGameEngine) -> GameState {
    serde_json::from_str(&engine_current_state_json(engine)).unwrap()
}

fn act(engine: &mut RustGameEngine, action: GameAction) -> GameState {
    let json = serde_json::to_string(&action).unwrap();
    serde_json::from_str(&engine_apply_action_json(engine, json).unwrap()).unwrap()
}

fn run_bot(engine: &mut RustGameEngine) -> GameState {
    let json = engine_process_ai_json(engine, "ai_1".into(), "easy".into(), 10).unwrap();
    serde_json::from_str(&json).unwrap()
}

#[test]
fn fixed_deck_deals_in_order_and_cuts_index_32() {
    let deck = tutorial_deck();
    let mut engine = new_game(&deck).unwrap();
    let dealt = state(&engine);
    assert_eq!(dealt.players[0].hand, deck[0..6]);
    assert_eq!(dealt.players[1].hand, deck[6..12]);
    assert_eq!(dealt.dealer_index, 0);

    for (player, cards) in [("ai_1", &deck[0..2]), ("human", &deck[10..12])] {
        for &card in cards {
            act(
                &mut engine,
                GameAction::DiscardToCrib {
                    player_id: player.into(),
                    card,
                },
            );
        }
    }
    let cut = act(
        &mut engine,
        GameAction::CutDeck {
            player_id: "human".into(),
        },
    );
    assert_eq!(cut.cut_card, Some(deck[32]));
    assert_eq!(cut.cut_card, Some(cut_card()));
}

#[test]
fn fixed_deck_must_be_52_unique_cards() {
    let deck = tutorial_deck();
    assert!(new_game(&deck[..51]).err().unwrap().contains("52 unique"));

    let mut duplicated = deck;
    duplicated[51] = duplicated[0];
    assert!(new_game(&duplicated).err().unwrap().contains("52 unique"));
}

#[test]
fn fixed_deck_rejects_bad_json() {
    let result = engine_new_with_deck(
        "g".into(),
        "a".into(),
        "A".into(),
        "b".into(),
        "B".into(),
        "nope".into(),
    );
    assert!(result.err().unwrap().contains("JSON parse error"));
}

/// Plays the guided hand against the easy bot exactly as the coach advises.
#[test]
fn guided_hand_scores_what_the_coach_teaches() {
    let mut engine = new_game(&tutorial_deck()).unwrap();
    let mut gs = run_bot(&mut engine);
    assert_eq!(gs.current_player_id.as_deref(), Some("human"));
    for &card in &learner_hand()[4..] {
        gs = act(
            &mut engine,
            GameAction::DiscardToCrib {
                player_id: "human".into(),
                card,
            },
        );
    }
    assert_eq!(gs.stage, GameStage::Cutting);
    assert_eq!(gs.current_player_id.as_deref(), Some("human"));
    gs = act(
        &mut engine,
        GameAction::CutDeck {
            player_id: "human".into(),
        },
    );

    while !gs
        .history
        .iter()
        .any(|e| matches!(e, GameHistoryEvent::CribCounted { .. }))
    {
        if gs.current_player_id.as_deref() == Some("ai_1") {
            gs = run_bot(&mut engine);
            continue;
        }
        let me = gs.players.iter().find(|p| p.id == "human").unwrap();
        let player_id = "human".to_string();
        let action = match gs.stage {
            GameStage::Counting => GameAction::CountHand { player_id },
            _ => match me
                .hand
                .iter()
                .find(|x| gs.pegging_count + x.pegging_value() as i32 <= 31)
            {
                Some(&card) => GameAction::PlayCard { player_id, card },
                None => GameAction::Go { player_id },
            },
        };
        gs = act(&mut engine, action);
    }

    let hands: Vec<(String, i32)> = gs
        .history
        .iter()
        .filter_map(|e| match e {
            GameHistoryEvent::HandCounted {
                player_id,
                total_points,
                ..
            } => Some((player_id.clone(), *total_points)),
            _ => None,
        })
        .collect();
    assert_eq!(hands, [("human".into(), 9), ("ai_1".into(), 3)]);

    // The bot lays the eighth card, so the last-card point is its.
    let last_play = gs.history.iter().rev().find_map(|e| match e {
        GameHistoryEvent::CardPlayed {
            player_id,
            scoring_reason,
            ..
        } => Some((player_id.as_str(), scoring_reason.as_deref())),
        _ => None,
    });
    assert_eq!(last_play, Some(("ai_1", Some("Last card"))));
    assert!(gs.history.iter().any(|e| matches!(
        e,
        GameHistoryEvent::CribCounted {
            total_points: 4,
            ..
        }
    )));
}

#[test]
fn guided_keep_is_a_run_of_five_and_two_fifteens() {
    let keep = &learner_hand()[..4];
    let mut all = keep.to_vec();
    all.push(cut_card());
    assert_eq!(count_15s(&all), 4);
    assert_eq!(count_runs(&all), 5);
    assert_eq!(calculate_hand_score(keep, cut_card(), false), 9);
    assert_eq!(analyze_all_discards(&learner_hand(), false)[0].keep, keep);
}

#[test]
fn discard_lesson_keep_is_the_best_one() {
    let keep = [
        c(Rank::Five, Suit::Spades),
        c(Rank::Ten, Suit::Diamonds),
        c(Rank::Jack, Suit::Clubs),
        c(Rank::Queen, Suit::Hearts),
    ];
    let mut hand = keep.to_vec();
    hand.push(c(Rank::Two, Suit::Diamonds));
    hand.push(c(Rank::Eight, Suit::Spades));
    assert_eq!(count_15s(&keep) + count_pairs(&keep) + count_runs(&keep), 9);
    assert_eq!(analyze_all_discards(&hand, false)[0].keep, keep);
}

#[test]
fn counting_lesson_scores_thirteen() {
    let hand = [
        c(Rank::Seven, Suit::Diamonds),
        c(Rank::Eight, Suit::Spades),
        c(Rank::Nine, Suit::Clubs),
        c(Rank::Jack, Suit::Hearts),
    ];
    let cut = c(Rank::Eight, Suit::Hearts);
    let mut all = hand.to_vec();
    all.push(cut);
    assert_eq!(count_15s(&all), 4);
    assert_eq!(count_pairs(&all), 2);
    assert_eq!(count_runs(&all), 6);
    assert_eq!(count_flushes(&hand, cut, false), 0);
    assert_eq!(count_nobs(&hand, cut), 1);
    assert_eq!(calculate_hand_score(&hand, cut, false), 13);
}

/// The pegging lesson's exchange, played card for card, both ways the
/// learner can order the last two. The learner's final card is the last of the
/// hand, so it scores 1 on top of its run.
#[test]
fn pegging_lesson_exchange_scores_as_taught() {
    let four = c(Rank::Four, Suit::Spades);
    let three = c(Rank::Three, Suit::Diamonds);
    let five = c(Rank::Five, Suit::Diamonds);
    let six = c(Rank::Six, Suit::Hearts);
    for (last_four, expected) in [
        ([four, five, three, six], [0, 0, 3, 5]),
        ([four, six, three, five], [0, 0, 0, 5]),
    ] {
        let bot = [
            c(Rank::Eight, Suit::Diamonds),
            c(Rank::Seven, Suit::Hearts),
            four,
            three,
        ];
        let me = [
            c(Rank::Seven, Suit::Spades),
            c(Rank::Nine, Suit::Clubs),
            five,
            six,
        ];
        let spare = [
            c(Rank::King, Suit::Clubs),
            c(Rank::Queen, Suit::Clubs),
            c(Rank::King, Suit::Hearts),
            c(Rank::Queen, Suit::Diamonds),
        ];
        // The learner deals here so that the opponent leads.
        let mut deck: Vec<Card> = me.to_vec();
        deck.extend(&spare[..2]);
        deck.extend(&bot);
        deck.extend(&spare[2..]);
        for &suit in &Suit::ALL {
            for &rank in &Rank::ALL {
                if !deck.contains(&c(rank, suit)) {
                    deck.push(c(rank, suit));
                }
            }
        }
        let mut engine = engine_new_with_deck(
            "g".into(),
            "me".into(),
            "Me".into(),
            "opp".into(),
            "Opp".into(),
            serde_json::to_string(&deck).unwrap(),
        )
        .unwrap();
        for (i, card) in spare.into_iter().enumerate() {
            let player_id = if i < 2 { "me" } else { "opp" }.to_string();
            act(&mut engine, GameAction::DiscardToCrib { player_id, card });
        }
        let mut gs = act(
            &mut engine,
            GameAction::CutDeck {
                player_id: "opp".into(),
            },
        );
        let mut plays = vec![bot[0], me[0], bot[1], me[1]];
        plays.extend(last_four);
        for card in plays {
            while gs.pegging_count == 31 {
                let player_id = gs.current_player_id.clone().unwrap();
                gs = act(&mut engine, GameAction::Go { player_id });
            }
            let player_id = gs.current_player_id.clone().unwrap();
            gs = act(&mut engine, GameAction::PlayCard { player_id, card });
        }
        let points: Vec<i32> = gs
            .history
            .iter()
            .filter_map(|e| match e {
                GameHistoryEvent::CardPlayed { points_scored, .. } => Some(*points_scored),
                _ => None,
            })
            .collect();
        assert_eq!(points[..4], [0, 2, 2, 2]);
        assert_eq!(points[4..], expected);
    }
}
