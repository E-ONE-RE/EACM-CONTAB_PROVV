CLASS /eacm/cl_mte_posting_apj DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES if_apj_rt_run.
    INTERFACES if_apj_dt_defaults.
    DATA p_max TYPE i VALUE 300.
protected section.
private section.
ENDCLASS.



CLASS /EACM/CL_MTE_POSTING_APJ IMPLEMENTATION.


  METHOD if_apj_dt_defaults~fill_attribute_defaults.
    p_max = 300.
  ENDMETHOD.


  METHOD if_apj_rt_run~execute.
    NEW /eacm/cl_mte_posting_worker( )->run_pending(
      EXPORTING iv_max_requests = p_max
      IMPORTING ev_already_running = DATA(lv_already_running) ).

    SELECT SINGLE @abap_true
      FROM /eacm/job_mte
      WHERE status = 'I'
         OR status = 'W'
*         OR status = 'E'
      INTO @DATA(lv_more_requests).

    SELECT SINGLE @abap_true FROM /eacm/mte_req
      WHERE status = 'I'
      INTO @DATA(lv_more_selections).

    IF lv_already_running = abap_true
       OR lv_more_requests = abap_true OR lv_more_selections = abap_true.
      TRY.
          /eacm/cl_mte_posting_request=>schedule_processing_job(
            iv_delay_seconds = 30 ).
        CATCH /eacm/cx_eacm_posting INTO DATA(lx_schedule).
*          DATA(lv_schedule_text) = lx_schedule->get_text( ).
*          MESSAGE ID '00' TYPE 'E' NUMBER '398'
*            WITH lv_schedule_text
*            INTO DATA(lv_schedule_message).
            RAISE EXCEPTION TYPE cx_apj_rt_content
*            USING MESSAGE
            EXPORTING previous = lx_schedule.
      ENDTRY.
    ENDIF.
  ENDMETHOD.
ENDCLASS.
