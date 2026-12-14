# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Rough day', type: :request do
  let(:user) { create(:user) }

  before { sign_in user, scope: :user }

  it 'sends you to one of your own HappyThings from an earlier day' do
    old_one = create(:happy_thing, user:, title: 'Swimming in the lake', start_time: 3.days.ago)
    create(:happy_thing, user:, title: 'Written today', start_time: Time.zone.now)

    get rough_day_path

    expect(response).to redirect_to(happy_thing_path(old_one, rough_day: true))
  end

  it 'never picks a HappyThing that is only "Nein"' do
    create(:happy_thing, user:, title: 'Nein', start_time: 2.days.ago)
    create(:happy_thing, user:, title: ' nein! ', start_time: 2.days.ago)
    nice_one = create(:happy_thing, user:, title: 'Nein, I did not expect that cake', start_time: 2.days.ago)

    5.times do
      get rough_day_path
      expect(response).to redirect_to(happy_thing_path(nice_one, rough_day: true))
    end
  end

  it 'does not show the one you just saw again' do
    first = create(:happy_thing, user:, title: 'First', start_time: 2.days.ago)
    second = create(:happy_thing, user:, title: 'Second', start_time: 2.days.ago)

    get rough_day_path(last: first.id)

    expect(response).to redirect_to(happy_thing_path(second, rough_day: true))
  end

  it 'does not show HappyThings of friends' do
    friend = create(:user)
    create(:friendship, user:, friend:, accepted: true)
    create(:happy_thing, user: friend, title: 'Not mine', start_time: 2.days.ago)

    get rough_day_path

    expect(response).to redirect_to(root_path)
  end

  it 'goes back home with a note when there is nothing from earlier days yet' do
    get rough_day_path

    expect(response).to redirect_to(root_path)
    expect(flash[:notice]).to eq(I18n.t('happy_things.rough_day_none'))
  end

  it 'offers another one on the HappyThing page' do
    old_one = create(:happy_thing, user:, title: 'Swimming in the lake', start_time: 3.days.ago)

    get happy_thing_path(old_one, rough_day: true)

    expect(response.body).to include(I18n.t('happy_things.rough_day_another'))
    expect(response.body).to include(rough_day_path(last: old_one.id))
  end
end
